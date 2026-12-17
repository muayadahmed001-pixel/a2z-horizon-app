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
//
// v16.9.14 (REQ العميل «اضاف حساب ولا يتم حفظه وعرضه — لازم يخزن في
// قاعدة البيانات MySQL + تأكد من بقية الخدمات الجديدة»):
// كل الخدمات أعلاه صارت «الخادم أولاً» — تُخزَّن في MySQL عبر
// /api/finance/* وتُكتب نسخة مرآة في قاعدة الجهاز للعرض الأوفلاين،
// وعند الانقطاع تُنفَّذ محلياً وتُدفَع تلقائياً عند عودة الاتصال
// (طابور finance_pending_ops). جلسة الضيف (بلا توكن) تبقى محلية كما هي.
// ============================================================
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ledger.dart';
import 'engine.dart';
import 'models.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../core/network/api_client.dart';
import '../core/network/api_config.dart';
import '../core/network/api_exception.dart';
import '../core/network/endpoints.dart';
import '../core/server_meta.dart';

/// رسالة أعمال عربية من الخادم يجب عرضها للمستخدم كما هي —
/// توقف التنفيذ المحلي (الخادم رفض العملية لسبب منطقي: رصيد/سقف/صلاحيات)
class _ServerBizError implements Exception {
  final String message;
  const _ServerBizError(this.message);
  @override
  String toString() => message;
}

class FinanceEngine {
  final Engine eng;
  FinanceEngine(this.eng);

  Future<Database> get db async => eng.db;

  // ============================================================
  // v16.9.14 — طبقة المزامنة الخادمية المشتركة
  // ============================================================
  static bool? _hasAuthToken;
  static String? _myServerId;
  static DateTime _srvFailUntil = DateTime.fromMillisecondsSinceEpoch(0);

  Future<bool> _loggedIn() async {
    if (_hasAuthToken != null) return _hasAuthToken!;
    try {
      final prefs = await SharedPreferences.getInstance();
      _hasAuthToken = (prefs.getString(ApiConfig.tokenKey) ?? '').isNotEmpty;
    } catch (_) {
      _hasAuthToken = false;
    }
    return _hasAuthToken!;
  }

  /// معرف المستخدم على الخادم (UUID) — يُجلب مرة واحدة لكل جلسة من GET /api/auth/me
  Future<String?> _serverUserId() async {
    if (_myServerId != null) return _myServerId;
    try {
      final res = await ApiClient.instance.get(Endpoints.me);
      final u = res['user'];
      final id = (u is Map ? u['id'] : null)?.toString();
      if (id != null && id.isNotEmpty) _myServerId = id;
    } catch (_) {}
    return _myServerId;
  }

  /// تحويل المبلغ العشري من الخادم (وحدات كبرى كسلسلة decimal(20,8))
  /// إلى وحدات الجهاز الصغرى (0.01) المستخدمة في المحرك المحلي
  static int _minor(String dec) {
    final v = double.tryParse(dec.trim()) ?? 0;
    return (v * 100).round();
  }

  /// تحويل وحدات الجهاز الصغرى إلى سلسلة عشرية للخادم
  static String _majorStr(int minor) {
    final v = minor / 100.0;
    return v.toStringAsFixed(2);
  }

  /// معرف جيب الخادم بعملة معينة — لعمليات الخادم التي تتطلب pocketId (UUID)
  Future<String?> _serverPocketIdByCurrency(String currency) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.walletPockets);
      const keys = ['pockets', 'items', 'list', 'data', 'results'];
      var raw = ServerResponse.list(res['wallet'], keys: keys, fromJson: ServerResponse.mapItem);
      if (raw.isEmpty) raw = ServerResponse.list(res, keys: keys, fromJson: ServerResponse.mapItem);
      for (final p in raw) {
        final cur = ServerResponse.str(p['currency'] ?? p['cur'] ?? p['code']).toUpperCase();
        if (cur == currency.toUpperCase()) {
          final id = ServerResponse.str(p['id']);
          if (id.isNotEmpty) return id;
        }
      }
    } catch (_) {}
    return null;
  }

  /// استدعاء خادمي موحّد: يعيد الجسم عند ok=true، null عند الانقطاع أو جلسة
  /// الضيف، ويرمي _ServerBizError عند رسالة أعمال عربية يجب عرضها للمستخدم.
  /// بعد فشل اتصال حقيقي تُفشَل المحاولات فوراً لمدة 30 ثانية (نمط قاطع
  /// الدائرة نفسه المطبق في ApiClient) حتى لا تتجمد الأزرار على الشبكات الضعيفة.
  Future<Map<String, dynamic>?> _srv(String path, {String method = 'GET', Map<String, dynamic>? data}) async {
    if (!await _loggedIn()) return null;
    if (ApiClient.isServerSuspectedOffline || DateTime.now().isBefore(_srvFailUntil)) return null;
    try {
      final res = method == 'GET'
          ? await ApiClient.instance.get(path)
          : await ApiClient.instance.post(path, data: data);
      if (res['ok'] == true) return res;
      throw _ServerBizError((res['error'] ?? 'فشل الطلب على الخادم').toString());
    } on _ServerBizError {
      rethrow;
    } on ApiException catch (e) {
      // انقطاع اتصال حقيقي (بلا كود استجابة) → نافذة إجفال قصيرة + أوفلاين
      if (e.statusCode == null) {
        _srvFailUntil = DateTime.now().add(const Duration(seconds: 30));
        return null;
      }
      // 401/403: جلسة منتهية أو غير مصرح → سلوك محلي كالضيف
      if (e.statusCode == 401 || e.statusCode == 403) return null;
      // رسالة أعمال من الخادم (جسم يحمل error) → اعرضها للمستخدم
      final raw = e.rawData;
      if (raw is Map && raw['error'] != null) throw _ServerBizError(e.message);
      // 404 لمسار غير موجود (خادم أقدم من التطبيق) → أوفلاين
      return null;
    } catch (_) {
      _srvFailUntil = DateTime.now().add(const Duration(seconds: 30));
      return null;
    }
  }

  Future<Map<String, dynamic>?> _srvPost(String path, Map<String, dynamic> data) =>
      _srv(path, method: 'POST', data: data);

  /// تسجيل عملية مؤجلة في طابور المزامنة (تُدفَع عند أول قائمة ناجحة)
  Future<void> _queueOp(int userId, String op, {String? remoteId, String? payload}) async {
    try {
      final d = await db;
      await d.insert('finance_pending_ops', {
        'userId': userId,
        'op': op,
        'remoteId': remoteId,
        'payload': payload,
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  /// دفع العمليات المؤجلة لأنواع محددة — يعيد true إن لم يبق عمليات معلقة
  /// من هذه الأنواع (أو أن الطابور كان فارغاً)، وfalse إن ما زلنا أوفلاين
  Future<bool> _flushOps(int userId, List<String> ops) async {
    final d = await db;
    final marks = List.filled(ops.length, '?').join(', ');
    final rows = await d.query('finance_pending_ops',
        where: 'userId = ? AND op IN ($marks)', whereArgs: [userId, ...ops]);
    if (rows.isEmpty) return true;
    for (final row in rows) {
      final op = row['op'] as String;
      final rid = row['remoteId'] as String?;
      final payload = row['payload'] as String?;
      try {
        Map<String, dynamic>? res;
        switch (op) {
          case 'PM_DELETE':
            res = rid == null ? null : await _srvPost(Endpoints.financePmDelete, {'id': rid});
            break;
          case 'PM_DEFAULT':
            res = rid == null ? null : await _srvPost(Endpoints.financePmDefault, {'id': rid});
            break;
          case 'VOUCHER_CANCEL':
            res = rid == null ? null : await _srvPost(Endpoints.financeVoucherCancel, {'id': rid});
            break;
          case 'GIFT_CANCEL':
            res = rid == null ? null : await _srvPost(Endpoints.financeGiftCancel, {'id': rid});
            break;
          case 'DP_CANCEL':
            res = rid == null ? null : await _srvPost(Endpoints.financeDpCancel, {'id': rid});
            break;
          case 'PFO_REMOVE':
            // الخادم يقبل allowedUserId (هاتف/معرف) — نحمله في payload
            res = payload == null ? null : await _srvPost(Endpoints.financePfoRemoveAllowee, {'allowedUserId': payload});
            break;
          default:
            res = null;
        }
        if (res == null) return false; // أوفلاين — أجّل البقية
        // نجح الدفع — احذف العملية من الطابور + الأثر الجانبي المحلي حيث يلزم
        await d.delete('finance_pending_ops', where: 'id = ?', whereArgs: [row['id']]);
        if (op == 'PM_DELETE' && rid != null) {
          await d.delete('payment_methods', where: 'remoteId = ? AND userId = ?', whereArgs: [rid, userId]);
        }
      } on _ServerBizError {
        // الخادم رفض العملية المؤجلة (حُذفت من جهاز آخر مثلاً) — أسقطها من الطابور
        await d.delete('finance_pending_ops', where: 'id = ?', whereArgs: [row['id']]);
        if (op == 'PM_DELETE' && rid != null) {
          await d.delete('payment_methods', where: 'remoteId = ? AND userId = ?', whereArgs: [rid, userId]);
        }
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  // ==================== وسائل الدفع المضافة ====================
  // v16.9.14 (REQ العميل): الحسابات تُخزَّن في MySQL على الخادم — تظهر على
  // كل الأجهزة، والقائمة تدمج صفوف الخادم في الكاش المحلي وتدفع ما أُضيف أوفلاين.

  /// مزامنة حساباتي مع الخادم: طابور مؤجل → دفع الإضافات الأوفلاين →
  /// جلب ودمج قائمة MySQL → حذف المحذوف على الخادم. أي فشل لا يكسر القراءة.
  Future<void> _syncPaymentMethods(int userId) async {
    try {
      if (!await _flushOps(userId, const ['PM_DELETE', 'PM_DEFAULT'])) return;
      final d = await db;
      // دفع الحسابات المضافة أوفلاين (بلا معرف خادم)
      final pending = await d.query('payment_methods', where: 'userId = ? AND remoteId IS NULL', whereArgs: [userId]);
      for (final row in pending) {
        try {
          final res = await _srvPost(Endpoints.financePmAdd, {
            'kind': row['kind'],
            'providerName': row['providerName'],
            'holderName': row['holderName'],
            'accountNumber': row['accountNumber'],
            if (row['phone'] != null) 'phone': row['phone'],
            'currency': row['currency'],
          });
          final rid = res?['id']?.toString();
          if (res != null && rid != null && rid.isNotEmpty) {
            await d.update('payment_methods', {'remoteId': rid}, where: 'id = ?', whereArgs: [row['id']]);
          } else if (res == null) {
            return; // أوفلاين — البقية في الجولة القادمة
          }
        } on _ServerBizError {
          // الخادم رفض صفًا محلياً قديماً — ابقه محلياً وانتقل للقائمة
        } catch (_) {
          return;
        }
      }
      // جلب ودمج قائمة الخادم
      final res = await _srv(Endpoints.financePmList);
      if (res == null || res['items'] is! List) return;
      final serverIds = <String>{};
      for (final item in (res['items'] as List)) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final rid = (m['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        serverIds.add(rid);
        final data = <String, Object?>{
          'userId': userId,
          'kind': (m['kind'] ?? 'EWALLET').toString(),
          'providerName': (m['providerName'] ?? '').toString(),
          'holderName': (m['holderName'] ?? '').toString(),
          // الخادم يعيد الرقم مقنّعاً فقط — الأرقام الكاملة لا تخرج من MySQL
          'accountNumber': (m['maskedNumber'] ?? '').toString(),
          'phone': m['phone']?.toString(),
          'currency': (m['currency'] ?? 'YER').toString(),
          'isDefault': (m['isDefault'] == true || m['isDefault'] == 1) ? 1 : 0,
          'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
        };
        final existing = await d.query('payment_methods', where: 'remoteId = ? AND userId = ?', whereArgs: [rid, userId]);
        if (existing.isEmpty) {
          await d.insert('payment_methods', {...data, 'remoteId': rid});
        } else {
          // حدّث بيانات الخادم مع الحفاظ على حقول الربط المحلية (linkStatus...)
          await d.update('payment_methods', data, where: 'id = ?', whereArgs: [existing.first['id']]);
        }
      }
      // حذف المحذوف على الخادم — مزامنة عبر الأجهزة
      final locals = await d.query('payment_methods', where: 'userId = ? AND remoteId IS NOT NULL', whereArgs: [userId]);
      for (final r in locals) {
        if (!serverIds.contains(r['remoteId'])) {
          await d.delete('payment_methods', where: 'id = ?', whereArgs: [r['id']]);
        }
      }
    } catch (_) {
      // المزامنة تحسين — أي فشل لا يكسر القراءة المحلية
    }
  }

  Future<List<PaymentMethod>> listPaymentMethods(int userId) async {
    // v16.9.14: الخادم أولاً — ثم القراءة من الكاش المحلي (يعمل أوفلاين أيضاً)
    await _syncPaymentMethods(userId);
    final d = await db;
    // جدول payment_methods قد يكون ناقصاً على قواعد الجهاز القديمة —
    // نُنشئه آلياً عند أول قراءة بدل رمي استثناء يظهر «تعذر تحميل حساباتك»
    // v16.28 إصلاح: كان الاستعلام بلا whereArgs فيرمي
    // «Expected 1 parameters, got 0» ويصعد ليعطّل تحميل مكاتب التوصيل
    // وسلات الإهداء في صفحة الدفع (try واحدة تجمعها كلها)
    try {
      final rows = await d.query('payment_methods', where: 'userId = ?', whereArgs: [userId], orderBy: 'isDefault DESC, id ASC');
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
          remoteId TEXT,
          createdAt TEXT NOT NULL
        )''');
      await dbObj.execute('CREATE INDEX IF NOT EXISTS idx_pm_user ON payment_methods(userId)');
      final rows = await d.query('payment_methods', where: 'userId = ?', whereArgs: [userId], orderBy: 'isDefault DESC, id ASC');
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
    // v16.9.16 (REQ العميل «اريد ان يحفظ بالسيرفر اي قاعدة البيانات mysql بشكل صحيح
    // وليس انه يقول تم الحفظ ولم يحفظ»): ممنوع النجاح الزائف — ثلاث حالات صادقة فقط:
    // 1) نجح حفظ الخادم → «حُفظ في قاعدة بيانات المنصة (MySQL)» (success)
    // 2) الخادم رفض منطقياً → رسالة الخادم العربية كما هي (فشل)
    // 3) تعذر الوصول للخادم (انقطاع/جلسة ضيف/خادم متوقف) → حفظ محلي + تحذير
    //    برتقالي صريح في الرسالة والبطاقة بأن الصف «ليس على الخادم بعد»
    final bool authed = await _loggedIn();
    final bool srvDown =
        ApiClient.isServerSuspectedOffline || DateTime.now().isBefore(_srvFailUntil);
    try {
      final res = await _srvPost(Endpoints.financePmAdd, {
        'kind': kind.toUpperCase(),
        'providerName': providerName.trim(),
        'holderName': holderName.trim(),
        'accountNumber': accountNumber.trim(),
        if (phone?.trim().isNotEmpty == true) 'phone': phone!.trim(),
        'currency': currency,
      });
      final rid = res?['id']?.toString();
      if (res != null && rid != null && rid.isNotEmpty) {
        await d.transaction((txn) async {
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
            'remoteId': rid,
            'createdAt': DateTime.now().toIso8601String(),
          });
        });
        return OpResult(true, 'أُضيف الحساب وحُفظ في قاعدة بيانات المنصة (MySQL) — يظهر على كل أجهزتك',
            data: {'serverSaved': true});
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع أو جلسة ضيف — التنفيذ المحلي بالأسفل مع تحذير صادق
    }
    // الحفظ المحلي مع تحذير صريح: الصف لم يصل قاعدة بيانات المنصة بعد
    final String warnMsg;
    if (!authed) {
      warnMsg = 'حُفظ الحساب على هذا الجهاز فقط — ليُخزَّن في قاعدة بيانات المنصة (MySQL) سجّل الدخول بنفس الحساب وسيُرفع تلقائياً';
    } else if (srvDown) {
      warnMsg = 'الخادم غير متصل حالياً — حُفظ الحساب على الجهاز وسيُرفع تلقائياً إلى قاعدة بيانات المنصة عند عودة الاتصال';
    } else {
      warnMsg = 'تعذر الوصول إلى خادم المنصة الآن — حُفظ الحساب على الجهاز وسيُرفع تلقائياً إلى قاعدة بيانات المنصة عند توفر الاتصال';
    }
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
        return OpResult(true, warnMsg, data: {'serverSaved': false});
      });
    } catch (_) {
      return OpResult(false, 'تعذر حفظ الحساب — تحقق من البيانات وأعد المحاولة');
    }
  }

  Future<OpResult> deletePaymentMethod({required int userId, required int id}) async {
    final d = await db;
    final rows = await d.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
    if (rows.isEmpty) return OpResult(false, 'وسيلة الدفع غير موجودة');
    final rid = rows.first['remoteId'] as String?;
    if (rid != null && rid.isNotEmpty) {
      // صف خادمي — احذفه من MySQL أولاً
      try {
        final res = await _srvPost(Endpoints.financePmDelete, {'id': rid});
        if (res != null) {
          await d.delete('payment_methods', where: 'id = ?', whereArgs: [id]);
          return OpResult(true, 'حُذف الحساب من قاعدة بيانات المنصة');
        }
      } on _ServerBizError {
        // حُذف من جهاز آخر أو غير موجود — نظّف الكاش المحلي
        await d.delete('payment_methods', where: 'id = ?', whereArgs: [id]);
        return OpResult(true, 'حُذف الحساب');
      } catch (_) {}
      // أوفلاين — احذف محلياً وأجّل حذف الخادم في الطابور
      await d.delete('payment_methods', where: 'id = ?', whereArgs: [id]);
      await _queueOp(userId, 'PM_DELETE', remoteId: rid);
      return OpResult(true, 'حُذف الحساب — سيُحذف من الخادم تلقائياً عند توفر الاتصال');
    }
    // صف محلي (أُضيف أوفلاين أو جلسة ضيف)
    final n = await d.delete('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
    if (n != 1) return OpResult(false, 'وسيلة الدفع غير موجودة');
    return OpResult(true, 'حُذفت وسيلة الدفع');
  }

  Future<OpResult> setDefaultPaymentMethod({required int userId, required int id}) async {
    final d = await db;
    final rows = await d.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
    if (rows.isEmpty) return OpResult(false, 'وسيلة الدفع غير موجودة');
    final rid = rows.first['remoteId'] as String?;
    String msg = 'صارت وسيلة الدفع الافتراضية';
    if (rid != null && rid.isNotEmpty) {
      try {
        final res = await _srvPost(Endpoints.financePmDefault, {'id': rid});
        if (res != null) msg = 'صارت الافتراضية — محفوظة في الخادم';
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {
        await _queueOp(userId, 'PM_DEFAULT', remoteId: rid);
        msg = 'صارت الافتراضية — ستتزامن مع الخادم عند توفر الاتصال';
      }
    }
    return d.transaction((txn) async {
      final n = await txn.rawUpdate('UPDATE payment_methods SET isDefault = 1 WHERE id = ? AND userId = ?', [id, userId]);
      if (n != 1) return OpResult(false, 'وسيلة الدفع غير موجودة');
      await txn.rawUpdate('UPDATE payment_methods SET isDefault = 0 WHERE userId = ? AND id != ?', [userId, id]);
      return OpResult(true, msg);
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
  // v16.9.14: نِيَات الدفع المباشر تُخزَّن في MySQL — تُنشأ على الخادم أولاً
  // وتُكتب نسخة مرآة محلية، والقائمة تُدمج من الخادم في كل قراءة.

  /// بدء دفعة مباشرة: يعرض حساب المنصة المناسب وينشئ نية دفع بانتظار الإيداع
  Future<OpResult> directPayStart({
    required int userId,
    int? paymentMethodId,
    required String kind, // EWALLET | BANK
    required int amount,
    String currency = 'YER',
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    // الخادم أولاً — مع وسيلة الدفع الخادمية إن كانت مرتبطة بصف MySQL
    String? serverPmId;
    if (paymentMethodId != null) {
      final d0 = await db;
      final pmRows = await d0.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [paymentMethodId, userId]);
      if (pmRows.isEmpty) return OpResult(false, 'وسيلة الدفع المختارة غير موجودة');
      serverPmId = pmRows.first['remoteId'] as String?;
    }
    try {
      final res = await _srvPost(Endpoints.financeDpStart, {
        'kind': kind.toUpperCase(),
        'amount': _majorStr(amount),
        'currency': currency,
        if (serverPmId != null && serverPmId.isNotEmpty) 'paymentMethodId': serverPmId,
      });
      if (res != null) {
        final dpNumber = (res['dpNumber'] ?? '').toString();
        final rid = (res['id'] ?? '').toString();
        final label = (res['platformAccountLabel'] ?? '').toString();
        final d = await db;
        final localId = await d.insert('direct_pay_intents', {
          'dpNumber': dpNumber,
          'userId': userId,
          'paymentMethodId': paymentMethodId,
          'kind': kind.toUpperCase(),
          'platformAccountLabel': label,
          'amount': amount,
          'currency': currency,
          'status': 'WAITING_DEPOSIT',
          if (rid.isNotEmpty) 'remoteId': rid,
          'createdAt': DateTime.now().toIso8601String(),
        });
        return OpResult(true, 'أُنشئت عملية الدفع المباشر $dpNumber — محفوظة في الخادم', data: {
          'dpId': localId,
          'dpNumber': dpNumber,
          'platformAccountLabel': label,
          'amount': amount,
          'currency': currency,
        });
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع/ضيف — التنفيذ المحلي
    }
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
      return OpResult(true, 'أُنشئت عملية الدفع المباشر $dpNumber — ستتزامن مع الخادم عند الاتصال', data: {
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
    final rows = await d.query('direct_pay_intents', where: 'id = ? AND userId = ?', whereArgs: [dpId, userId]);
    if (rows.isEmpty) return OpResult(false, 'عملية الدفع غير موجودة');
    final local = rows.first;
    final st = local['status'] as String;
    if (st != 'WAITING_DEPOSIT') return OpResult(false, 'هذه العملية ليست بانتظار الإيداع');
    final rid = local['remoteId'] as String?;
    if (rid != null && rid.isNotEmpty) {
      // صف خادمي — الخادم يصدر الرمز ويرسله SMS + إشعاراً
      try {
        final res = await _srvPost(Endpoints.financeDpArrived, {'id': rid, 'claimRef': claimRef.trim()});
        if (res != null) {
          await d.update('direct_pay_intents', {
            'status': 'CODE_ISSUED',
            'claimRef': claimRef.trim(),
          }, where: 'id = ?', whereArgs: [dpId]);
          final sentTo = (res['sentTo'] ?? '').toString();
          return OpResult(true, sentTo.isNotEmpty
              ? 'وصل الدفع — أُرسل رمز التأكيد إلى هاتف $sentTo (تحقق من الرسائل والإشعارات)'
              : 'وصل الدفع — أُرسل رمز التأكيد إلى هاتفك (تحقق من الرسائل والإشعارات)',
              data: {'dpId': dpId, 'sentTo': sentTo});
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {}
      // أوفلاين — التنفيذ المحلي بالأسفل (الرمز يصل عبر إشعار التطبيق)
    }
    return d.transaction((txn) async {
      // المطابقة: المودع يطابق صاحب النية (بالاسم الرباعي) — في المحاكاة المحلية
      // نطابق المرجع فقط؛ الربط الفعلي بالمحافظ/البنوك يجري على الخادم لاحقاً
      final code = (100000 + Random().nextInt(900000)).toString();
      final codeExp = DateTime.now().add(const Duration(minutes: 15)).toIso8601String();
      await txn.update('direct_pay_intents', {
        'status': 'CODE_ISSUED',
        'claimRef': claimRef.trim(),
        'confirmCode': code,
        'codeExpiresAt': codeExp,
      }, where: 'id = ?', whereArgs: [dpId]);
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
    final rows = await d.query('direct_pay_intents', where: 'id = ? AND userId = ?', whereArgs: [dpId, userId]);
    if (rows.isEmpty) return OpResult(false, 'عملية الدفع غير موجودة');
    final st = rows.first['status'] as String;
    if (st == 'CONFIRMED') return OpResult(false, 'لا يمكن إلغاء عملية مؤكدة');
    final rid = rows.first['remoteId'] as String?;
    if (rid != null && rid.isNotEmpty) {
      try {
        final res = await _srvPost(Endpoints.financeDpCancel, {'id': rid});
        if (res != null) {
          await d.update('direct_pay_intents', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [dpId]);
          return OpResult(true, 'أُلغيت عملية الدفع المباشر — محفوظة في الخادم');
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {}
      await d.update('direct_pay_intents', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [dpId]);
      await _queueOp(userId, 'DP_CANCEL', remoteId: rid);
      return OpResult(true, 'أُلغيت العملية — سيُلغى نظيرها في الخادم تلقائياً عند الاتصال');
    }
    await d.update('direct_pay_intents', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [dpId]);
    return OpResult(true, 'أُلغيت عملية الدفع المباشر');
  }

  /// مزامنة نِيَات الدفع المباشر من الخادم إلى الكاش المحلي
  Future<void> _syncDirectPays(int userId) async {
    try {
      if (!await _flushOps(userId, const ['DP_CANCEL'])) return;
      final d = await db;
      final res = await _srv(Endpoints.financeDpList);
      if (res == null || res['items'] is! List) return;
      final serverIds = <String>{};
      for (final item in (res['items'] as List)) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final rid = (m['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        serverIds.add(rid);
        final data = <String, Object?>{
          'dpNumber': (m['dpNumber'] ?? '').toString(),
          'userId': userId,
          'kind': (m['kind'] ?? 'EWALLET').toString(),
          'amount': _minor((m['amount'] ?? '0').toString()),
          'currency': (m['currency'] ?? 'YER').toString(),
          'status': (m['status'] ?? 'WAITING_DEPOSIT').toString(),
          'claimRef': m['claimRef']?.toString(),
          'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
        };
        final existing = await d.query('direct_pay_intents', where: 'remoteId = ? AND userId = ?', whereArgs: [rid, userId]);
        if (existing.isEmpty) {
          await d.insert('direct_pay_intents', {...data, 'remoteId': rid});
        } else {
          await d.update('direct_pay_intents', data, where: 'id = ?', whereArgs: [existing.first['id']]);
        }
      }
      final locals = await d.query('direct_pay_intents', where: 'userId = ? AND remoteId IS NOT NULL', whereArgs: [userId]);
      for (final r in locals) {
        if (!serverIds.contains(r['remoteId'])) {
          await d.delete('direct_pay_intents', where: 'id = ?', whereArgs: [r['id']]);
        }
      }
    } catch (_) {}
  }

  Future<List<DirectPayIntent>> myDirectPays(int userId) async {
    await _syncDirectPays(userId);
    final d = await db;
    // v16.28 إصلاح: whereArgs الناقص كان يرمي استعلاماً معطوباً
    final rows = await d.query('direct_pay_intents', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC', limit: 30);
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
  // v16.9.14: القسائم تُخزَّن في MySQL — الإصدار يجري على الخادم أولاً
  // (قيد مزدوج حقيقي من جيب المُصدر إلى أمانة القسائم) ثم نسخة مرآة محلية.

  String _genVoucherCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random();
    final body = List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
    return 'A2Z-$body';
  }

  /// مزامنة القسائم: دفع إصدارات الأوفلاين → دفع إلغاءات الأوفلاين →
  /// جلب ودمج قائمة الخادم (بالمفتاح code الفريد) → حذف المحذوف خادمياً
  Future<void> _syncVouchers(int userId) async {
    try {
      if (!await _flushOps(userId, const ['VOUCHER_CANCEL'])) return;
      final d = await db;
      // دفع القسائم المصدرة أوفلاين (مصدري أنا وبلا معرف خادم)
      final pending = await d.query('vouchers',
          where: 'remoteId IS NULL AND senderUserId = ? AND status = ?', whereArgs: [userId, 'ACTIVE']);
      for (final row in pending) {
        try {
          final cur = (row['currency'] ?? 'YER').toString();
          final spid = await _serverPocketIdByCurrency(cur);
          if (spid == null) return; // أوفلاين — لاحقاً
          final res = await _srvPost(Endpoints.financeVoucherSend, {
            'mode': row['kind'],
            'amount': _majorStr(((row['amount'] ?? 0) as num).toInt()),
            'pocketId': spid,
            'currency': cur,
            if (row['recipientPhone'] != null) 'recipientPhone': row['recipientPhone'],
            if (row['note'] != null) 'note': row['note'],
          });
          final rid = ((res?['voucher'] as Map?)?['id'] ?? '').toString();
          if (res != null && rid.isNotEmpty) {
            await d.update('vouchers', {'remoteId': rid, 'ownerUserId': userId}, where: 'id = ?', whereArgs: [row['id']]);
          } else if (res == null) {
            return;
          }
        } on _ServerBizError {
          // الخادم رفض قسيمة أوفلاين قديمة (رصيد/عملة) — ابقها محلية
        } catch (_) {
          return;
        }
      }
      final res = await _srv(Endpoints.financeVoucherList);
      if (res == null || res['items'] is! List) return;
      final serverIds = <String>{};
      final mySid = await _serverUserId();
      for (final item in (res['items'] as List)) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final rid = (m['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        serverIds.add(rid);
        // تحديد دوري: مُصدر أو مستلم — بالمقارنة مع معرفي الخادمي أو الهاتف
        final senderIsMe = mySid != null && (m['issuerUserId'] ?? '').toString() == mySid;
        final recipientIsMe = mySid != null && (m['recipientUserId'] ?? '').toString() == mySid;
        final data = <String, Object?>{
          'code': (m['code'] ?? '').toString(),
          'kind': (m['kind'] ?? 'CUSTOM').toString(),
          'senderUserId': senderIsMe ? userId : null,
          'recipientUserId': recipientIsMe ? userId : null,
          'recipientPhone': m['recipientPhone']?.toString(),
          'amount': _minor((m['amount'] ?? '0').toString()),
          'currency': (m['currency'] ?? 'YER').toString(),
          'storeId': null, // قفل المتجر الخادمي بمعرف UUID — لا يُحوَّل لمفاتيح الجهاز
          'sourceLabel': m['sourceLabel']?.toString(),
          'note': m['note']?.toString(),
          'status': (m['status'] ?? 'ACTIVE').toString(),
          'expiresAt': (m['expiresAt'] ?? '').toString(),
          'redeemedAt': m['redeemedAt']?.toString(),
          'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
          'ownerUserId': userId,
        };
        final existing = await d.query('vouchers', where: 'code = ?', whereArgs: [data['code']]);
        if (existing.isEmpty) {
          await d.insert('vouchers', {...data, 'remoteId': rid});
        } else {
          // حافظ على redeemedOrderId المحلي إن وجد — حدّث بقية الحقول
          await d.update('vouchers', data, where: 'id = ?', whereArgs: [existing.first['id']]);
        }
      }
      final locals = await d.query('vouchers', where: 'remoteId IS NOT NULL');
      for (final r in locals) {
        if (!serverIds.contains(r['remoteId'])) {
          await d.delete('vouchers', where: 'id = ?', whereArgs: [r['id']]);
        }
      }
    } catch (_) {}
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
    final issuer = await eng.userById(d, issuerUserId);
    final pocket = await eng.pocketById(d, pocketId);
    if (pocket.currency == null) return OpResult(false, 'اختر جيباً نقدياً لإصدار القسيمة');
    if (pocket.balance < amount) {
      return OpResult(false, 'الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
    }
    // القسيمة المرتبطة بمتجر تكون للمتاجر نفسها (قسيمة تسويقية للمتجر) أو هدية قابلة للاستخدام في متجر محدد
    final cur = pocket.currency!;
    String? rPhone = recipientPhone?.trim();

    // v16.9.14: الخادم أولاً — إصدار حقيقي في MySQL بقيد مزدوج من جيب المُصدر
    try {
      final spid = await _serverPocketIdByCurrency(cur);
      if (spid != null) {
        final res = await _srvPost(Endpoints.financeVoucherSend, {
          'mode': mode.toUpperCase(),
          'amount': _majorStr(amount),
          'pocketId': spid,
          'currency': cur,
          'expiresInDays': expiresInDays,
          if (rPhone != null && rPhone.isNotEmpty) 'recipientPhone': rPhone,
          if (note?.trim().isNotEmpty == true) 'note': note!.trim(),
        });
        if (res != null) {
          final v = (res['voucher'] ?? {}) as Map;
          final code = (v['code'] ?? '').toString();
          final rid = (v['id'] ?? '').toString();
          final exp = (v['expiresAt'] ?? DateTime.now().add(Duration(days: expiresInDays)).toIso8601String()).toString();
          await d.transaction((txn) async {
            await Ledger.movePocket(txn, pocket.id, -amount);
            await Ledger.entry(txn,
                opType: Ops.voucherIssue,
                note: 'إصدار قسيمة $code (${mode == 'MARKETING' ? 'تسويقية' : mode == 'RANDOM' ? 'عشوائية' : 'مخصصة'}) بقيمة ${Money.fmt(amount, withSymbol: true, cur: cur)} — محفوظة في الخادم (${res['entryNumber'] ?? ''})',
                currency: cur,
                amount: amount,
                actorId: issuerUserId,
                refType: 'VOUCHER',
                lines: [
                  (Acct.clientCash, 'DEBIT', amount),
                  (Acct.vouchersEscrow, 'CREDIT', amount),
                ]);
            await txn.insert('vouchers', {
              'code': code,
              'kind': mode.toUpperCase(),
              'senderUserId': issuerUserId,
              'recipientUserId': null,
              'recipientPhone': rPhone,
              'amount': amount,
              'currency': cur,
              'storeId': storeId,
              'sourceLabel': issuer.name,
              'note': note?.trim(),
              'status': 'ACTIVE',
              'expiresAt': exp,
              'createdAt': DateTime.now().toIso8601String(),
              'remoteId': rid.isEmpty ? null : rid,
              'ownerUserId': issuerUserId,
            });
          });
          return OpResult(true, 'أُصدرت القسيمة $code بنجاح — محفوظة في قاعدة بيانات المنصة', data: {
            'voucherId': null,
            'code': code,
            'amount': amount,
            'currency': cur,
            'recipientUserId': null,
          });
        }
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع — التنفيذ المحلي
    }

    return d.transaction((txn) async {
      int? recipient = recipientUserId;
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
          note: 'إصدار قسيمة $code (${mode == 'MARKETING' ? 'تسويقية' : mode == 'RANDOM' ? 'عشوائية' : 'مخصصة'}) بقيمة ${Money.fmt(amount, withSymbol: true, cur: cur)}${storeId != null ? ' — مقفلة على متجر #$storeId' : ''}',
          currency: cur,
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
        'currency': cur,
        'storeId': storeId,
        'sourceLabel': issuer.name,
        'note': note?.trim(),
        'status': 'ACTIVE',
        'expiresAt': exp,
        'createdAt': DateTime.now().toIso8601String(),
        'ownerUserId': issuerUserId,
      });
      if (recipient != null) {
        await Ledger.notify(txn, recipient, 'استلمت قسيمة 🎁',
            'قسيمة بقيمة ${Money.fmt(amount, withSymbol: true, cur: cur)} — الرمز: $code — صالحة حتى ${Dates.dayKey(DateTime.parse(exp))} — تُستخدم للدفع والتسوق ولا تُسترد نقداً',
            type: 'finance');
      }
      return OpResult(true, 'أُصدرت القسيمة $code بنجاح — ستتزامن مع الخادم عند توفر الاتصال', data: {
        'voucherId': id,
        'code': code,
        'amount': amount,
        'currency': cur,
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
    // v16.9.14: القائمة تُدمج من MySQL (قسائمي + ما استلمته بأي جهاز)
    await _syncVouchers(userId);
    final d = await db;
    return d.transaction((txn) async {
      await _expireVouchers(txn);
      final rows = await txn.query('vouchers',
          where: 'recipientUserId = ? OR senderUserId = ? OR (recipientPhone IS NOT NULL AND recipientPhone = (SELECT phone FROM users WHERE id = ?)) OR ownerUserId = ?',
          whereArgs: [userId, userId, userId, userId],
          orderBy: 'id DESC',
          limit: 100);
      return rows.map(Voucher.fromMap).toList();
    });
  }

  /// v16.21 (واجهات العميل — REQ «مسح قسيمة QR»): مطالبة قسيمة برمزها لتُضاف
  /// لرصيد المستلم — تعمل إن كانت نشطة/جزئية ولم تنتهِ صلاحيتها وغير مهدية
  /// (بلا مستلم وبلا رقم هاتف). يُطبَّع الرمز (مع بادئة «A2Z-» أو بدونها)،
  /// والقسيمة المهدية لمستخدم آخر تُرفض، والقسيمة التي في رصيدك أصلاً
  /// تُعاد برسالة ودّية — بأسلوب validateVoucherForOrder (يرمي OpFail).
  Future<OpResult> claimVoucherByCode({required int userId, required String code}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        await _expireVouchers(txn);
        final raw = code.trim().toUpperCase();
        if (raw.isEmpty) throw OpFail('أدخل رمز القسيمة');
        // تطبيع الرمز: الماسح قد يمرر الرمز مع البادئة أو بدونها — نجرّب الصيغتين
        final candidates = raw.startsWith('A2Z-') ? [raw, raw.substring(4)] : ['A2Z-$raw', raw];
        Map<String, Object?>? row;
        for (final c in candidates) {
          final rows = await txn.query('vouchers', where: 'UPPER(code) = ?', whereArgs: [c], limit: 1);
          if (rows.isNotEmpty) {
            row = rows.first;
            break;
          }
        }
        if (row == null) throw OpFail('القسيمة غير موجودة — تحقق من الرمز');
        final v = Voucher.fromMap(row);
        if (v.recipientUserId == userId) throw OpFail('القسيمة في رصيدك أصلاً');
        if (v.recipientUserId != null) throw OpFail('هذه القسيمة مهدية لمستخدم آخر');
        if (v.recipientPhone != null && v.recipientPhone!.trim().isNotEmpty) {
          throw OpFail('هذه القسيمة مهدية لرقم هاتف آخر');
        }
        if (v.status != 'ACTIVE' && v.status != 'PARTIAL') throw OpFail('القسيمة ${v.statusLabelAr}');
        if (v.isExpired) throw OpFail('انتهت صلاحية القسيمة');
        if (v.remainingAmount <= 0) throw OpFail('استُنفدت هذه القسيمة');
        await txn.update('vouchers', {'recipientUserId': userId}, where: 'id = ?', whereArgs: [v.id]);
        return OpResult(true, 'أُضيفت القسيمة ${v.code} إلى رصيدك 🎁', data: {
          'voucherId': v.id,
          'code': v.code,
          'amount': v.amount,
          'currency': v.currency,
          'remaining': v.remainingAmount,
          'expiresAt': v.expiresAt,
        });
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إضافة القسيمة — أعد المحاولة');
    }
  }

  /// إلغاء قسيمة قبل استعمالها — يرجع المبلغ لجيب المُصدر
  Future<OpResult> cancelVoucher({required int userId, required int voucherId}) async {
    final d = await db;
    final rows = await d.query('vouchers', where: 'id = ?', whereArgs: [voucherId]);
    if (rows.isEmpty) return OpResult(false, 'القسيمة غير موجودة');
    final v = Voucher.fromMap(rows.first);
    final rid = v.remoteId;
    // v16.28 إصلاح أمني (B2): فحص ملكية قبل أي مسار — كان مسار الخادم
    // (والسقوط الأوفلاين بعد فشله) يخصم ويقيّد بلا أي تحقق من أن الطالب
    // يملك القسيمة، فيإلغاء قسيمة غيرك وهو أوفلاين يضخّم جيبك نقدياً.
    final isIssuer = v.senderUserId == userId;
    final isOwner = v.ownerUserId == userId;
    if (!isIssuer && !isOwner) return OpResult(false, 'الإلغاء متاح لمُصدر القسيمة فقط');
    if (v.status != 'ACTIVE') return OpResult(false, 'لا يمكن إلغاء قسيمة مستعملة أو منتهية');
    if (rid != null && rid.isNotEmpty) {
      // صف خادمي — ألغه في MySQL أولاً ثم النسخة المرآة
      try {
        final res = await _srvPost(Endpoints.financeVoucherCancel, {'id': rid});
        if (res != null) {
          await _mirrorVoucherCancel(d, userId, voucherId, v, serverEntry: (res['entryNumber'] ?? '').toString());
          return OpResult(true, 'أُلغيت القسيمة وعاد المبلغ لجيبك — محفوظة في الخادم');
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {}
      // أوفلاين — ألغِ محلياً وأجّل إلغاء الخادم
      await _mirrorVoucherCancel(d, userId, voucherId, v);
      await _queueOp(userId, 'VOUCHER_CANCEL', remoteId: rid);
      return OpResult(true, 'أُلغيت القسيمة — سيُلغى نظيرها في الخادم تلقائياً عند الاتصال');
    }
    // قسيمة محلية (أوفلاين أو ضيف)
    return d.transaction((txn) async {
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

  /// المرآة المحلية لإلغاء قسيمة خادمية — عودة القيمة للجيب بنفس العملة
  Future<void> _mirrorVoucherCancel(Database d, int userId, int voucherId, Voucher v, {String serverEntry = ''}) async {
    try {
      await d.transaction((txn) async {
        final pocket = await eng.mainPocket(txn, userId);
        final amountYer = v.currency == 'YER' ? v.amount : await eng.convert(txn, v.amount, v.currency, 'YER');
        if (pocket.currency == v.currency) {
          await Ledger.movePocket(txn, pocket.id, v.amount);
        }
        await Ledger.entry(txn,
            opType: Ops.voucherIssue,
            note: 'إلغاء قسيمة ${v.code}${serverEntry.isNotEmpty ? ' — قيد الخادم $serverEntry' : ''}',
            currency: v.currency,
            amount: v.amount,
            actorId: userId,
            refType: 'VOUCHER',
            lines: [
              (Acct.vouchersEscrow, 'DEBIT', amountYer),
              (Acct.clientCash, 'CREDIT', amountYer),
            ]);
        await txn.update('vouchers', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [voucherId]);
      });
    } catch (_) {}
  }

  /// فحص قسيمة للدفع في طلب — يستدعى من محرك الطلبات
  /// v16.20: النشطة والجزئية قابلة للاستخدام (الجزئية فيها رصيد باقٍ)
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
    if (v.status != 'ACTIVE' && v.status != 'PARTIAL') throw OpFail('القسيمة ${v.statusLabelAr}');
    if (v.isExpired) throw OpFail('انتهت صلاحية القسيمة');
    if (v.remainingAmount <= 0) throw OpFail('استُنفدت هذه القسيمة');
    if (v.recipientUserId != null && v.recipientUserId != userId) {
      throw OpFail('هذه القسيمة مهدية لمستخدم آخر');
    }
    if (v.storeId != null && v.storeId != storeId) {
      throw OpFail('هذه القسيمة مقفلة على متجر محدد — لا تُقبل الدفع في متجر آخر');
    }
    if (v.amount <= 0) throw OpFail('قيمة القسيمة غير صالحة');
    return v;
  }

  /// استهلاك القسيمة في طلب — v16.20 استخدام جزئي:
  /// [appliedAmount] هو المبلغ المصروف فعلاً (بصيغة عملة القسيمة)؛
  /// ما زاد يبقى رصيداً في القسيمة (حالة PARTIAL) والمنصرف يُصدر «رصيد مستحق» للتاجر.
  Future<int> consumeVoucherForOrder(
    DatabaseExecutor txn, {
    required Voucher voucher,
    required int appliedAmount,
    required int orderId,
    required String orderCode,
    required int storeId,
    required int merchantUserId,
    required int userId,
    DateTime? at,
  }) async {
    final applied = appliedAmount.clamp(0, voucher.remainingAmount);
    if (applied <= 0) throw OpFail('مبلغ القسيمة المطبق غير صالح');
    final newUsed = voucher.usedAmount + applied;
    final fullyRedeemed = newUsed >= voucher.amount;
    await txn.update('vouchers', {
      'usedAmount': newUsed,
      'status': fullyRedeemed ? 'REDEEMED' : 'PARTIAL',
      'redeemedAt': fullyRedeemed ? (at ?? DateTime.now()).toIso8601String() : voucher.redeemedAt,
      'redeemedUserId': userId,
      'redeemedOrderId': fullyRedeemed ? orderId : voucher.redeemedOrderId,
    }, where: 'id = ?', whereArgs: [voucher.id]);
    await Ledger.entry(txn,
        opType: Ops.voucherRedeem,
        note: 'دفع بقسيمة ${voucher.code} للطلب $orderCode — ${fullyRedeemed ? "صُرفت كاملة" : "صرف جزئي: بقي ${Money.fmt(voucher.amount - newUsed, withSymbol: true, cur: voucher.currency)}"}',
        currency: voucher.currency,
        amount: applied,
        actorId: userId,
        refType: 'ORDER',
        refId: orderId,
        at: at,
        lines: [
          (Acct.vouchersEscrow, 'DEBIT', applied),
          (Acct.merchantPending, 'CREDIT', applied),
        ]);
    await txn.insert('merchant_pending', {
      'merchantUserId': merchantUserId,
      'storeId': storeId,
      'orderId': orderId,
      'orderCode': orderCode,
      'amount': applied,
      'currency': voucher.currency,
      'kind': 'CREDIT',
      'sourceLabel': 'دفع بقسيمة ${voucher.code} (جزئي: $applied من ${voucher.amount})',
      'status': 'PENDING',
      'createdAt': (at ?? DateTime.now()).toIso8601String(),
    });
    return applied;
  }

  // ==================== إهداء سلة مشتريات ====================
  // v16.9.14: سلات الإهداء تُخزَّن في MySQL — الإنشاء على الخادم أولاً
  // (حجز رصيد حقيقي في أمانة إهداء السلات) ثم نسخة مرآة محلية.

  /// مزامنة سلات الإهداء: دفع إلغاءات الأوفلاين → جلب ودمج قائمة الخادم
  /// (بالمفتاح giftNumber الفريد) → حذف المحذوف خادمياً
  Future<void> _syncGifts(int userId) async {
    try {
      if (!await _flushOps(userId, const ['GIFT_CANCEL'])) return;
      final d = await db;
      final res = await _srv(Endpoints.financeGiftList);
      if (res == null || res['items'] is! List) return;
      final serverIds = <String>{};
      final mySid = await _serverUserId();
      for (final item in (res['items'] as List)) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final rid = (m['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        serverIds.add(rid);
        final senderIsMe = mySid != null && (m['senderUserId'] ?? '').toString() == mySid;
        final recipientIsMe = mySid != null && (m['recipientUserId'] ?? '').toString() == mySid;
        final data = <String, Object?>{
          'giftNumber': (m['giftNumber'] ?? '').toString(),
          'senderUserId': senderIsMe ? userId : 0, // 0 = مُرسل من جهاز آخر
          'recipientUserId': recipientIsMe ? userId : null,
          'recipientName': (m['recipientName'] ?? '').toString(),
          'recipientPhone': (m['recipientPhone'] ?? '').toString(),
          'recipientAddress': (m['recipientAddress'] ?? '').toString(),
          'recipientLat': double.tryParse((m['recipientLat'] ?? '').toString()),
          'recipientLng': double.tryParse((m['recipientLng'] ?? '').toString()),
          'pocketId': 0, // جيب الخادم بمعرف UUID — العودة عند الإلغاء عبر الخادم
          'amount': _minor((m['amount'] ?? '0').toString()),
          'currency': (m['currency'] ?? 'YER').toString(),
          'deliveryMode': (m['deliveryMode'] ?? 'SINGLE_STORE').toString(),
          'status': (m['status'] ?? 'ACTIVE').toString(),
          'spentAmount': _minor((m['spentAmount'] ?? '0').toString()),
          'note': m['note']?.toString(),
          'expiresAt': (m['expiresAt'] ?? '').toString(),
          'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
          'ownerUserId': userId,
        };
        final existing = await d.query('gift_baskets', where: 'giftNumber = ?', whereArgs: [data['giftNumber']]);
        if (existing.isEmpty) {
          await d.insert('gift_baskets', {...data, 'remoteId': rid});
        } else {
          await d.update('gift_baskets', data, where: 'id = ?', whereArgs: [existing.first['id']]);
        }
      }
      final locals = await d.query('gift_baskets', where: 'remoteId IS NOT NULL');
      for (final r in locals) {
        if (!serverIds.contains(r['remoteId'])) {
          await d.delete('gift_baskets', where: 'id = ?', whereArgs: [r['id']]);
        }
      }
    } catch (_) {}
  }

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
    final sender = await eng.userById(d, senderUserId);
    final pocket = await eng.pocketById(d, pocketId);
    if (pocket.currency == null) return OpResult(false, 'اختر جيباً نقدياً لسلة الإهداء');
    if (pocket.balance < amount) {
      return OpResult(false, 'الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
    }
    final cur = pocket.currency!;

    // v16.9.14: الخادم أولاً — حجز حقيقي في MySQL
    try {
      final spid = await _serverPocketIdByCurrency(cur);
      if (spid != null) {
        final res = await _srvPost(Endpoints.financeGiftCreate, {
          'pocketId': spid,
          'amount': _majorStr(amount),
          'recipientName': recipientName.trim(),
          'recipientPhone': recipientPhone.trim(),
          'recipientAddress': recipientAddress.trim(),
          if (recipientLat != null) 'recipientLat': recipientLat.toString(),
          if (recipientLng != null) 'recipientLng': recipientLng.toString(),
          'deliveryMode': deliveryMode,
          'expiresInDays': expiresInDays,
          if (note?.trim().isNotEmpty == true) 'note': note!.trim(),
        });
        if (res != null) {
          final g = (res['gift'] ?? {}) as Map;
          final giftNumber = (g['giftNumber'] ?? '').toString();
          final rid = (g['id'] ?? '').toString();
          final exp = (g['expiresAt'] ?? DateTime.now().add(Duration(days: expiresInDays)).toIso8601String()).toString();
          await d.transaction((txn) async {
            await Ledger.movePocket(txn, pocket.id, -amount);
            await Ledger.entry(txn,
                opType: Ops.giftBasket,
                note: 'حجز سلة إهداء $giftNumber لـ${recipientName.trim()} — ${Money.fmt(amount, withSymbol: true, cur: cur)} — محفوظة في الخادم (${res['entryNumber'] ?? ''})',
                currency: cur,
                amount: amount,
                actorId: senderUserId,
                refType: 'GIFT_BASKET',
                lines: [
                  (Acct.clientCash, 'DEBIT', amount),
                  (Acct.giftEscrow, 'CREDIT', amount),
                ]);
            await txn.insert('gift_baskets', {
              'giftNumber': giftNumber,
              'senderUserId': senderUserId,
              'recipientUserId': null,
              'recipientName': recipientName.trim(),
              'recipientPhone': recipientPhone.trim(),
              'recipientAddress': recipientAddress.trim(),
              'recipientLat': recipientLat,
              'recipientLng': recipientLng,
              'pocketId': pocket.id,
              'amount': amount,
              'currency': cur,
              'deliveryMode': deliveryMode,
              'status': 'ACTIVE',
              'spentAmount': 0,
              'note': note?.trim(),
              'expiresAt': exp,
              'createdAt': DateTime.now().toIso8601String(),
              'remoteId': rid.isEmpty ? null : rid,
              'ownerUserId': senderUserId,
            });
          });
          return OpResult(true, 'أُنشئت سلة الإهداء $giftNumber — محفوظة في قاعدة بيانات المنصة', data: {
            'giftId': null,
            'giftNumber': giftNumber,
            'amount': amount,
            'currency': cur,
            'recipientBound': false,
          });
        }
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع — التنفيذ المحلي
    }

    return d.transaction((txn) async {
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
          note: 'حجز سلة إهداء $giftNumber لـ${recipientName.trim()} — ${Money.fmt(amount, withSymbol: true, cur: cur)}',
          currency: cur,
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
        'currency': cur,
        'deliveryMode': deliveryMode,
        'status': 'ACTIVE',
        'spentAmount': 0,
        'note': note?.trim(),
        'expiresAt': exp,
        'createdAt': DateTime.now().toIso8601String(),
        'ownerUserId': senderUserId,
      });
      if (recipient != null) {
        await Ledger.notify(txn, recipient, 'أهداك سلة مشتريات 🛒',
            '${sender.name} أهداك سلة بقيمة ${Money.fmt(amount, withSymbol: true, cur: cur)} ($giftNumber) — اتسوق وادفع من السلة. عنوانك: ${recipientAddress.trim()}',
            type: 'finance');
      }
      return OpResult(true, 'أُنشئت سلة الإهداء $giftNumber — ستتزامن مع الخادم عند توفر الاتصال', data: {
        'giftId': id,
        'giftNumber': giftNumber,
        'amount': amount,
        'currency': cur,
        'recipientBound': recipient != null,
      });
    });
  }

  Future<List<GiftBasket>> myGiftBaskets(int userId) async {
    await _syncGifts(userId);
    final d = await db;
    final rows = await d.query('gift_baskets',
        where: 'senderUserId = ? OR recipientUserId = ? OR ownerUserId = ?', whereArgs: [userId, userId, userId],
        orderBy: 'id DESC', limit: 50);
    return rows.map(GiftBasket.fromMap).toList();
  }

  Future<OpResult> cancelGiftBasket({required int userId, required int giftId}) async {
    final d = await db;
    final rows = await d.query('gift_baskets', where: 'id = ?', whereArgs: [giftId]);
    if (rows.isEmpty) return OpResult(false, 'سلة الإهداء غير موجودة');
    final g = GiftBasket.fromMap(rows.first);
    final rid = g.remoteId;
    // v16.28 إصلاح أمني (B2): فحص ملكية قبل أي مسار — كذلك سلال الإهداء
    if (g.senderUserId != userId) return OpResult(false, 'الإلغاء متاح للمرسل فقط');
    if (g.status != 'ACTIVE') return OpResult(false, 'لا يمكن إلغاء سلة مستعملة أو منتهية');
    if (rid != null && rid.isNotEmpty) {
      // صف خادمي — ألغه في MySQL أولاً
      try {
        final res = await _srvPost(Endpoints.financeGiftCancel, {'id': rid});
        if (res != null) {
          await _mirrorGiftCancel(d, userId, giftId, g, serverEntry: (res['entryNumber'] ?? '').toString());
          return OpResult(true, 'أُلغيت السلة وعاد المبلغ لجيبك — محفوظة في الخادم');
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {}
      await _mirrorGiftCancel(d, userId, giftId, g);
      await _queueOp(userId, 'GIFT_CANCEL', remoteId: rid);
      return OpResult(true, 'أُلغيت السلة — سيُلغى نظيرها في الخادم تلقائياً عند الاتصال');
    }
    // سلة محلية (أوفلاين أو ضيف)
    return d.transaction((txn) async {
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

  /// المرآة المحلية لإلغاء سلة خادمية — عودة المبلغ لجيب بنفس العملة إن وجد
  Future<void> _mirrorGiftCancel(Database d, int userId, int giftId, GiftBasket g, {String serverEntry = ''}) async {
    try {
      await d.transaction((txn) async {
        final pocket = await eng.mainPocket(txn, userId);
        if (pocket.currency == g.currency) {
          await Ledger.movePocket(txn, pocket.id, g.amount);
        }
        await Ledger.entry(txn,
            opType: Ops.giftBasket,
            note: 'إلغاء سلة إهداء ${g.giftNumber}${serverEntry.isNotEmpty ? ' — قيد الخادم $serverEntry' : ''}',
            currency: g.currency,
            amount: g.amount,
            actorId: userId,
            refType: 'GIFT_BASKET',
            lines: [
              (Acct.giftEscrow, 'DEBIT', g.amount),
              (Acct.clientCash, 'CREDIT', g.amount),
            ]);
        await txn.update('gift_baskets', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [giftId]);
      });
    } catch (_) {}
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
  // v16.9.14: القوائم والطلبات تُخزَّن في MySQL — التحديد بالهاتف (سرية
  // مصرفية: الخادم لا يكشف معرفات المستخدمين) والاسم يأتي من الخادم مباشرة.

  /// مزامنة قائمة المسموح لهم — تُختم الصفوف المحلية القديمة بمعرفات الخادم
  /// عبر مطابقة الهاتف ثم تُدمج صفوف الخادم الجديدة
  Future<void> _syncPfoAllowees(int ownerUserId) async {
    try {
      final d = await db;
      final res = await _srv(Endpoints.financePfoAllowees);
      if (res == null || res['items'] is! List) return;
      for (final item in (res['items'] as List)) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final rid = (m['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        final allowedName = (m['allowedName'] ?? '').toString();
        final allowedPhone = (m['allowedPhone'] ?? '').toString();
        final data = <String, Object?>{
          'ownerUserId': ownerUserId,
          'allowedUserId': 0, // معرف خادمي — الاسم والهاتف يكفيان للعرض
          'capPerRequest': _minor((m['capPerRequest'] ?? '0').toString()),
          'capDaily': _minor((m['capDaily'] ?? '0').toString()),
          'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
          'remoteId': rid,
          'allowedName': allowedName,
          'allowedPhone': allowedPhone,
        };
        // مطابقة صف محلي قديم بنفس الهاتف → ختمه بمعرف الخادم بدل تكراره
        var matched = rid.isNotEmpty
            ? await d.query('pfo_allowees', where: 'remoteId = ? AND ownerUserId = ?', whereArgs: [rid, ownerUserId])
            : <Map<String, Object?>>[];
        if (matched.isEmpty && allowedPhone.isNotEmpty) {
          matched = await d.query('pfo_allowees',
              where: 'ownerUserId = ? AND remoteId IS NULL AND allowedPhone = ?',
              whereArgs: [ownerUserId, allowedPhone]);
        }
        if (matched.isEmpty) {
          await d.insert('pfo_allowees', data);
        } else {
          await d.update('pfo_allowees', data, where: 'id = ?', whereArgs: [matched.first['id']]);
        }
      }
    } catch (_) {}
  }

  Future<OpResult> pfoSetAllowee({
    required int ownerUserId,
    required int allowedUserId,
    required int capPerRequest,
    required int capDaily,
  }) async {
    if (allowedUserId == ownerUserId) return OpResult(false, 'لا يمكنك إضافة نفسك');
    if (capPerRequest < 0 || capDaily < 0) return OpResult(false, 'السقف لا يمكن أن يكون سالباً');
    final d = await db;
    // v16.9.14: الخادم أولاً — بالهاتف (سرية مصرفية: لا معرفات UUID بين المستخدمين)
    try {
      final target = await eng.userById(d, allowedUserId);
      final res = await _srvPost(Endpoints.financePfoSetAllowee, {
        'allowedPhone': target.phone,
        'capPerRequest': _majorStr(capPerRequest),
        'capDaily': _majorStr(capDaily),
      });
      if (res != null) {
        await d.transaction((txn) async {
          final existing = await txn.query('pfo_allowees',
              where: 'ownerUserId = ? AND allowedUserId = ?', whereArgs: [ownerUserId, allowedUserId]);
          if (existing.isEmpty) {
            await txn.insert('pfo_allowees', {
              'ownerUserId': ownerUserId,
              'allowedUserId': allowedUserId,
              'capPerRequest': capPerRequest,
              'capDaily': capDaily,
              'createdAt': DateTime.now().toIso8601String(),
              'allowedName': target.name,
              'allowedPhone': target.phone,
            });
          } else {
            await txn.update('pfo_allowees', {'capPerRequest': capPerRequest, 'capDaily': capDaily},
                where: 'id = ?', whereArgs: [existing.first['id']]);
          }
        });
        return OpResult(true, 'حُفظت الصلاحية والسقوف — محفوظة في قاعدة بيانات المنصة');
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع — التنفيذ المحلي
    }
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
          'allowedName': u.name,
          'allowedPhone': u.phone,
        });
      } else {
        await txn.update('pfo_allowees', {'capPerRequest': capPerRequest, 'capDaily': capDaily},
            where: 'id = ?', whereArgs: [existing.first['id']]);
      }
      await Ledger.notify(txn, allowedUserId, 'سُمح لك بطلب الدفع ✅',
          'صار بإمكانك طلب الدفع عنك بسقف ${Money.fmt(capPerRequest, withSymbol: true)} لكل طلب${capDaily > 0 ? ' و${Money.fmt(capDaily, withSymbol: true)} يومياً' : ''}',
          type: 'finance');
      return OpResult(true, 'حُفظت الصلاحية والسقوف — ستتزامن مع الخادم عند توفر الاتصال');
    });
  }

  Future<OpResult> pfoRemoveAllowee({required int ownerUserId, required int rowId}) async {
    final d = await db;
    // v16.9.14: تحديد الصف بدقة بمعرفه المحلي — صفوف الخادم تُحذف من MySQL أولاً
    final rows = await d.query('pfo_allowees', where: 'id = ? AND ownerUserId = ?', whereArgs: [rowId, ownerUserId]);
    if (rows.isEmpty) return OpResult(false, 'غير موجود في القائمة');
    final row = rows.first;
    final rid = row['remoteId'] as String?;
    if (rid != null && rid.isNotEmpty) {
      try {
        final res = await _srvPost(Endpoints.financePfoRemoveAllowee, {'id': rid});
        if (res != null) {
          await d.delete('pfo_allowees', where: 'id = ?', whereArgs: [rowId]);
          return OpResult(true, 'أُزيل من قائمة الدفع عنك — محفوظ في الخادم');
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {}
    }
    final n = await d.delete('pfo_allowees', where: 'id = ? AND ownerUserId = ?', whereArgs: [rowId, ownerUserId]);
    return n > 0 ? OpResult(true, 'أُزيل من قائمة الدفع عنك') : OpResult(false, 'غير موجود في القائمة');
  }

  Future<List<PfoAllowee>> pfoMyAllowees(int ownerUserId) async {
    await _syncPfoAllowees(ownerUserId);
    final d = await db;
    // v16.28 إصلاح: whereArgs الناقص كان يرمي استعلاماً معطوباً
    final rows = await d.query('pfo_allowees', where: 'ownerUserId = ?', whereArgs: [ownerUserId], orderBy: 'id DESC');
    return rows.map(PfoAllowee.fromMap).toList();
  }

  /// مزامنة طلبات الدفع عن الآخرين — الجانبين: الواردة عليّ وصادرة مني
  Future<void> _syncPfoRequests(int userId) async {
    try {
      final d = await db;
      // الواردة — أنا صاحب المحفظة المطلوب الدفع عنها
      final inc = await _srv(Endpoints.financePfoIncoming);
      if (inc != null && inc['items'] is List) {
        for (final item in (inc['items'] as List)) {
          if (item is! Map) continue;
          final m = Map<String, dynamic>.from(item);
          final rid = (m['id'] ?? '').toString();
          if (rid.isEmpty) continue;
          final data = <String, Object?>{
            'requestNumber': (m['requestNumber'] ?? '').toString(),
            'requesterUserId': 0, // طالب من جهاز آخر — الاسم من الخادم
            'ownerUserId': userId,
            'amount': _minor((m['amount'] ?? '0').toString()),
            'currency': (m['currency'] ?? 'YER').toString(),
            'purpose': m['purpose']?.toString(),
            'status': (m['status'] ?? 'PENDING').toString(),
            'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
            'remoteId': rid,
            'peerName': (m['requesterName'] ?? '').toString(),
          };
          final existing = await d.query('pfo_requests', where: 'remoteId = ?', whereArgs: [rid]);
          if (existing.isEmpty) {
            await d.insert('pfo_requests', data);
          } else {
            await d.update('pfo_requests', data, where: 'id = ?', whereArgs: [existing.first['id']]);
          }
        }
      }
      // الصادرة مني — طالب الدفع
      final mine = await _srv(Endpoints.financePfoMyRequests);
      if (mine != null && mine['items'] is List) {
        for (final item in (mine['items'] as List)) {
          if (item is! Map) continue;
          final m = Map<String, dynamic>.from(item);
          final rid = (m['id'] ?? '').toString();
          if (rid.isEmpty) continue;
          final data = <String, Object?>{
            'requestNumber': (m['requestNumber'] ?? '').toString(),
            'requesterUserId': userId,
            'ownerUserId': 0, // صاحب المحفظة من جهاز آخر
            'amount': _minor((m['amount'] ?? '0').toString()),
            'currency': (m['currency'] ?? 'YER').toString(),
            'purpose': m['purpose']?.toString(),
            'status': (m['status'] ?? 'PENDING').toString(),
            'decidedAt': m['decidedAt']?.toString(),
            'paidAt': m['paidAt']?.toString(),
            'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
            'remoteId': rid,
          };
          final existing = await d.query('pfo_requests', where: 'remoteId = ?', whereArgs: [rid]);
          if (existing.isEmpty) {
            await d.insert('pfo_requests', data);
          } else {
            await d.update('pfo_requests', data, where: 'id = ?', whereArgs: [existing.first['id']]);
          }
        }
      }
    } catch (_) {}
  }

  Future<List<PfoRequest>> pfoIncomingRequests(int ownerUserId, {String? status}) async {
    await _syncPfoRequests(ownerUserId);
    final d = await db;
    final rows = await d.query('pfo_requests',
        where: status != null ? 'ownerUserId = ? AND status = ?' : 'ownerUserId = ?',
        whereArgs: status != null ? [ownerUserId, status] : [ownerUserId],
        orderBy: 'id DESC', limit: 50);
    return rows.map(PfoRequest.fromMap).toList();
  }

  Future<List<PfoRequest>> pfoMyRequests(int requesterUserId) async {
    await _syncPfoRequests(requesterUserId);
    final d = await db;
    // v16.28 إصلاح: whereArgs الناقص كان يرمي استعلاماً معطوباً
    final rows = await d.query('pfo_requests', where: 'requesterUserId = ?', whereArgs: [requesterUserId], orderBy: 'id DESC', limit: 50);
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
    // v16.9.14: الخادم أولاً — بالهاتف (سرية مصرفية)
    try {
      final owner = await eng.userById(d, ownerUserId);
      final res = await _srvPost(Endpoints.financePfoRequest, {
        'ownerPhone': owner.phone,
        'amount': _majorStr(amount),
        'currency': currency,
        if (purpose?.trim().isNotEmpty == true) 'purpose': purpose!.trim(),
      });
      if (res != null) {
        final srvReq = (res['request'] ?? {}) as Map;
        final rid = (srvReq['id'] ?? '').toString();
        final reqNum = (srvReq['requestNumber'] ?? '').toString();
        await d.transaction((txn) async {
          await txn.insert('pfo_requests', {
            'requestNumber': reqNum,
            'requesterUserId': requesterUserId,
            'ownerUserId': ownerUserId,
            'amount': amount,
            'currency': currency,
            'purpose': purpose?.trim(),
            'status': 'PENDING',
            'createdAt': DateTime.now().toIso8601String(),
            'remoteId': rid.isEmpty ? null : rid,
          });
          await Ledger.notify(txn, ownerUserId, 'طلب دفع عنك 🙏',
              '${(await eng.userById(txn, requesterUserId)).name} يطلب دفع ${Money.fmt(amount, withSymbol: true, cur: currency)}${purpose != null && purpose.trim().isNotEmpty ? ' — ${purpose.trim()}' : ''} ($reqNum)',
              type: 'finance');
        });
        return OpResult(true, 'أُرسل طلب الدفع $reqNum إلى ${owner.name} — محفوظ في قاعدة بيانات المنصة');
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع — التنفيذ المحلي
    }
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
      return OpResult(true, 'أُرسل طلب الدفع $reqNum إلى ${owner.name} — ستتزامن مع الخادم عند توفر الاتصال');
    });
  }

  Future<OpResult> pfoRespond({
    required int ownerUserId,
    required int requestId,
    required bool approve,
  }) async {
    final d = await db;
    final rows = await d.query('pfo_requests', where: 'id = ?', whereArgs: [requestId]);
    if (rows.isEmpty) return OpResult(false, 'الطلب غير موجود');
    final r = PfoRequest.fromMap(rows.first);
    if (r.ownerUserId != ownerUserId) return OpResult(false, 'هذا الطلب موجه لمستخدم آخر');
    if (r.status != 'PENDING') return OpResult(false, 'الطلب حُسم مسبقاً');
    final rid = r.remoteId;
    if (rid != null && rid.isNotEmpty) {
      // صف خادمي — الحسم في MySQL أولاً
      try {
        final res = await _srvPost(Endpoints.financePfoRespond, {'id': rid, 'approve': approve});
        if (res != null) {
          await d.update('pfo_requests', {
            'status': approve ? 'APPROVED' : 'REJECTED',
            'decidedAt': DateTime.now().toIso8601String(),
          }, where: 'id = ?', whereArgs: [requestId]);
          return OpResult(true, approve ? 'وُافق على الطلب — اضغط «ادفع الآن» لإتمامه' : 'رُفض الطلب');
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {
        return OpResult(false, 'حسم الطلب يتطلب الاتصال بالخادم — تحقق من الشبكة وأعد المحاولة');
      }
      // الخادم غير متاح — لا حسم محلي لصف خادمي (طلب من جهاز آخر)
      return OpResult(false, 'حسم الطلب يتطلب الاتصال بالخادم — تحقق من الشبكة وأعد المحاولة');
    }
    return d.transaction((txn) async {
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
    final rows = await d.query('pfo_requests', where: 'id = ?', whereArgs: [requestId]);
    if (rows.isEmpty) return OpResult(false, 'الطلب غير موجود');
    final r = PfoRequest.fromMap(rows.first);
    if (r.ownerUserId != ownerUserId) return OpResult(false, 'هذا الطلب موجه لمستخدم آخر');
    if (r.status != 'APPROVED') return OpResult(false, 'المطلوب موافق عليه أولاً');
    final rid = r.remoteId;
    if (rid != null && rid.isNotEmpty) {
      // صف خادمي — الدفع في MySQL أولاً من جيب الخادم بنفس عملة الجهاز المختار
      final pocket0 = await eng.pocketById(d, pocketId);
      try {
        final spid = await _serverPocketIdByCurrency(pocket0.currency ?? 'YER');
        if (spid != null) {
          final res = await _srvPost(Endpoints.financePfoPay, {'id': rid, 'pocketId': spid});
          if (res != null) {
            await _mirrorPfoPay(d, ownerUserId, requestId, pocketId, r, serverEntry: (res['entryNumber'] ?? '').toString());
            return OpResult(true, 'دُفع ${Money.fmt(r.amount, withSymbol: true, cur: r.currency)} عن الطالب — محفوظ في قاعدة بيانات المنصة');
          }
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {
        return OpResult(false, 'الدفع من حساب خادمي يتطلب الاتصال بالخادم — تحقق من الشبكة وأعد المحاولة');
      }
      // الخادم غير متاح — لا دفع محلي لصف خادمي (المال الحقيقي على الخادم)
      return OpResult(false, 'الدفع من حساب خادمي يتطلب الاتصال بالخادم — تحقق من الشبكة وأعد المحاولة');
    }
    return d.transaction((txn) async {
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

  /// المرآة المحلية لدفع طلب خادمي — حركة بين الجيوب المحلية بنفس المنطق
  Future<void> _mirrorPfoPay(Database d, int ownerUserId, int requestId, int pocketId, PfoRequest r, {String serverEntry = ''}) async {
    try {
      await d.transaction((txn) async {
        final pocket = await eng.pocketById(txn, pocketId);
        if (pocket.currency == null) return;
        int debit = r.amount;
        if (pocket.currency != r.currency) {
          debit = await eng.convert(txn, r.amount, r.currency, pocket.currency!);
        }
        if (pocket.balance < debit) return; // المرآة لا تفرض — الخادم دفع فعلاً وسيُزامن الرصيد
        final owner = await eng.userById(txn, ownerUserId);
        final toPocket = await eng.ensurePocket(txn, r.requesterUserId, pocket.currency!);
        await Ledger.movePocket(txn, pocket.id, -debit);
        await Ledger.movePocket(txn, toPocket.id, debit);
        await Ledger.entry(txn,
            opType: Ops.pfoPay,
            note: 'دفع عن الآخرين ${r.requestNumber} — ${owner.name}${serverEntry.isNotEmpty ? ' — قيد الخادم $serverEntry' : ''}',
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
      });
    } catch (_) {}
  }

  // ==================== الدردشة المحفوظة ====================
  // v16.9.14: الرسائل بين المستخدمين تُخزَّن في MySQL — التحديد برقم الهاتف
  // (سرية مصرفية) والمفتاح المحلي يبقى كما هو مع ختم remoteId لكل رسالة خادمية.
  // دردشة المتاجر تبقى محلية إلى حين ربط معرفات المتاجر الخادمية بالسوق.

  static String threadKeyUsers(int a, int b) {
    final lo = min(a, b), hi = max(a, b);
    return 'u$lo:u$hi';
  }

  static String threadKeyStore(int userId, int storeId) => 'u$userId:s$storeId';

  /// هل المفتاح خيط مستخدمين (وليس متجراً)؟
  static bool isUserThread(String key) {
    final parts = key.split(':');
    return parts.length == 2 && parts[0].startsWith('u') && parts[1].startsWith('u');
  }

  Future<OpResult> chatSend({
    required int fromUserId,
    int? toUserId,
    int? storeId,
    required String body,
    // v16.18: مرفقات (صورة/صوت) + دور واسم المرسل — تُخزَّن في قاعدة الجهاز
    String kind = 'text',
    String? attachment,
    int? audioMs,
    String? senderRole,
    String? senderName,
    // v16.18: خيط صريح — ردود فريق المتجر تُكتب في خيط الزبون نفسه
    // (threadKeyStore كان يبني مفتاحاً من هوية المرسل فيتفرق رد التاجر لخيط منفصل)
    String? threadKeyOverride,
  }) async {
    final text = body.trim();
    final k = (kind == 'image' || kind == 'voice') ? kind : 'text';
    if (k == 'text' && text.isEmpty) return OpResult(false, 'اكتب رسالتك');
    if (k == 'text' && text.length > 1000) return OpResult(false, 'الرسالة طويلة جداً (الحد 1000 حرف)');
    // v16.18: حد المرفق ~260KB ثنائية (≈350KB نص base64) — يحترم سقف مساحة الخيوط
    if (attachment != null && attachment.length > 350000) return OpResult(false, 'حجم المرفق كبير جداً — الحد 260 كيلوبايت');
    if (toUserId == null && storeId == null) return OpResult(false, 'مستلم الدردشة غير محدد');
    final d = await db;
    // v16.9.14: رسالة مستخدم→مستخدم تُخزَّن في MySQL أولاً (بالبريد الهاتفي — سرية مصرفية)
    // v16.18: الرسائل بالمرفقات (صورة/صوت) تبقى محلية — قناة الخادم نصية فقط
    if (toUserId != null && k == 'text' && attachment == null) {
      try {
        final peer = await eng.userById(d, toUserId);
        final res = await _srvPost(Endpoints.financeChatSend, {'toPhone': peer.phone, 'body': text});
        if (res != null) {
          final rid = (res['id'] ?? '').toString();
          final now = DateTime.now();
          final key = threadKeyUsers(fromUserId, toUserId);
          await d.insert('chat_messages', {
            'threadKey': key,
            'fromUserId': fromUserId,
            'toUserId': toUserId,
            'storeId': null,
            'body': text,
            'createdAt': now.toIso8601String(),
            'expiresAt': now.add(const Duration(days: 7)).toIso8601String(),
            'remoteId': rid.isEmpty ? null : rid,
            'kind': 'text',
            'senderRole': senderRole,
            'senderName': senderName,
          });
          return OpResult(true, 'أُرسلت الرسالة — محفوظة في قاعدة بيانات المنصة');
        }
      } on _ServerBizError catch (e) {
        return OpResult(false, e.message);
      } catch (_) {
        // انقطاع — التنفيذ المحلي
      }
    }
    return d.transaction((txn) async {
      final s = await eng.settings(txn);
      final retentionDays = int.tryParse(s['chat.retentionDays'] ?? '') ?? 7;
      final maxMessages = int.tryParse(s['chat.maxMessages'] ?? '') ?? 200;
      final key = toUserId != null ? threadKeyUsers(fromUserId, toUserId) : (threadKeyOverride ?? threadKeyStore(fromUserId, storeId!));
      final now = DateTime.now();
      await txn.insert('chat_messages', {
        'threadKey': key,
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'storeId': storeId,
        'body': text.isEmpty && k != 'text' ? (k == 'image' ? '📷 صورة' : '🎙️ رسالة صوتية') : text,
        'createdAt': now.toIso8601String(),
        'expiresAt': now.add(Duration(days: retentionDays)).toIso8601String(),
        'kind': k,
        if (attachment != null) 'attachment': attachment,
        if (audioMs != null) 'audioMs': audioMs,
        'senderRole': senderRole,
        'senderName': senderName,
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
        final who = (senderName != null && senderName.isNotEmpty) ? senderName : from.name;
        await Ledger.notify(txn, toUserId, 'رسالة جديدة 💬',
            '$who: ${text.length > 60 ? '${text.substring(0, 60)}…' : text}', type: 'chat');
      } else if (storeId != null) {
        // v16.18: إشعار صاحب المتجر بوصول رسالة زبون على دردشة المتجر
        final st = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (st.isNotEmpty) {
          final ownerId = st.first['ownerId'] as int?;
          if (ownerId != null && ownerId != fromUserId) {
            final from = await eng.userById(txn, fromUserId);
            final who = (senderName != null && senderName.isNotEmpty) ? senderName : from.name;
            await Ledger.notify(txn, ownerId, 'رسالة زبون جديد 💬',
                '${st.first['name']}: $who — ${text.length > 50 ? '${text.substring(0, 50)}…' : text}', type: 'chat');
          }
        }
      }
      return OpResult(true, 'أُرسلت الرسالة — ستتزامن مع الخادم عند توفر الاتصال');
    });
  }

  Future<List<ChatMessage>> chatThread(String threadKey, {int? meId}) async {
    // v16.9.14: خيوط المستخدمين تُدمج من MySQL (رسائل الجهاز الآخر تظهر الآن)
    if (isUserThread(threadKey) && meId != null) {
      try {
        final parts = threadKey.split(':');
        final a = int.tryParse(parts[0].substring(1));
        final b = int.tryParse(parts[1].substring(1));
        final me = meId;
        if (a != null && b != null) {
          final peer = a == me ? b : a;
          if (peer > 0) {
            final d = await db;
            final peerRows = await d.query('users', where: 'id = ?', whereArgs: [peer]);
            final peerPhone = peerRows.isNotEmpty ? peerRows.first['phone'] as String? : null;
            if (peerPhone != null && peerPhone.isNotEmpty) {
              final res = await _srv('${Endpoints.financeChatThread}?peerPhone=$peerPhone');
              if (res != null && res['items'] is List) {
                final mySid = await _serverUserId();
                for (final item in (res['items'] as List)) {
                  if (item is! Map) continue;
                  final m = Map<String, dynamic>.from(item);
                  final rid = (m['id'] ?? '').toString();
                  if (rid.isEmpty) continue;
                  final fromIsMe = mySid != null && (m['fromUserId'] ?? '').toString() == mySid;
                  final data = <String, Object?>{
                    'threadKey': threadKey,
                    'fromUserId': fromIsMe ? me : peer,
                    'toUserId': fromIsMe ? peer : me,
                    'storeId': null,
                    'body': (m['body'] ?? '').toString(),
                    'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
                    'expiresAt': (m['expiresAt'] ?? DateTime.now().add(const Duration(days: 7)).toIso8601String()).toString(),
                  };
                  final existing = await d.query('chat_messages', where: 'remoteId = ?', whereArgs: [rid]);
                  if (existing.isEmpty) {
                    await d.insert('chat_messages', {...data, 'remoteId': rid});
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }
    final d = await db;
    return d.transaction((txn) async {
      await txn.rawUpdate('DELETE FROM chat_messages WHERE expiresAt < ?', [DateTime.now().toIso8601String()]);
      final rows = await txn.query('chat_messages',
          where: 'threadKey = ?', whereArgs: [threadKey], orderBy: 'id ASC', limit: 300);
      return rows.map(ChatMessage.fromMap).toList();
    });
  }

  /// v16.18: تعليم رسائل الخيط الوارد كمقروءة (لكل من غير المُعليم)
  Future<void> chatMarkRead(String threadKey, int viewerId) async {
    final d = await db;
    await d.update(
      'chat_messages',
      {'readAt': DateTime.now().toIso8601String()},
      where: 'threadKey = ? AND fromUserId != ? AND readAt IS NULL',
      whereArgs: [threadKey, viewerId],
    );
  }

  /// v16.18: خيوط دردشة متجر للتاجر وصلاحياته — آخر رسالة + غير المقروء + اسم الزبون
  Future<List<Map<String, Object?>>> chatStoreThreads(int storeId, int viewerId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT cm.threadKey,
             MAX(cm.id) AS lastId,
             SUM(CASE WHEN cm.readAt IS NULL AND cm.fromUserId != ? THEN 1 ELSE 0 END) AS unread
      FROM chat_messages cm
      WHERE cm.threadKey LIKE ?
      GROUP BY cm.threadKey
      ORDER BY lastId DESC''', [viewerId, '%:s$storeId']);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = r['threadKey'] as String;
      final last = await d.query('chat_messages', where: 'threadKey = ?', whereArgs: [key], orderBy: 'id DESC', limit: 1);
      final lastRow = last.isNotEmpty ? last.first : null;
      // اسم الزبون من مفتاح الخيط u{id}:s{store}
      final custId = int.tryParse(key.split(':').first.substring(1));
      String? custName;
      if (custId != null) {
        final u = await d.query('users', where: 'id = ?', whereArgs: [custId], limit: 1);
        if (u.isNotEmpty) custName = (u.first['name'] ?? u.first['username']) as String?;
      }
      out.add({
        'threadKey': key,
        'customerId': custId,
        'customerName': custName ?? 'زبون',
        'lastBody': lastRow?['body'] ?? '',
        'lastKind': lastRow?['kind'] ?? 'text',
        'lastAt': lastRow?['createdAt'] ?? '',
        'lastFrom': lastRow?['fromUserId'],
        'unread': (r['unread'] as int?) ?? 0,
      });
    }
    return out;
  }

  /// v16.25: صندوق محادثات العميل — المتاجر التي تواصل معها العميل مرتبة بالأحدث
  Future<List<Map<String, Object?>>> chatCustomerThreads(int customerId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT cm.threadKey,
             MAX(cm.id) AS lastId,
             MAX(cm.storeId) AS storeId,
             SUM(CASE WHEN cm.readAt IS NULL AND cm.fromUserId != ? THEN 1 ELSE 0 END) AS unread
      FROM chat_messages cm
      WHERE cm.threadKey LIKE ?
      GROUP BY cm.threadKey
      ORDER BY lastId DESC''', [customerId, 'u$customerId:s%']);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = r['threadKey'] as String;
      final last = await d.query('chat_messages', where: 'threadKey = ?', whereArgs: [key], orderBy: 'id DESC', limit: 1);
      final lastRow = last.isNotEmpty ? last.first : null;
      int? storeId = r['storeId'] as int?;
      if (storeId == null && key.contains(':s')) {
        storeId = int.tryParse(key.split(':s').last);
      }
      Map<String, Object?>? st;
      if (storeId != null) {
        final sRows = await d.query('stores', where: 'id = ?', whereArgs: [storeId], limit: 1);
        if (sRows.isNotEmpty) st = sRows.first;
      }
      out.add({
        'threadKey': key,
        'storeId': storeId,
        'storeName': st?['name'] ?? 'متجر #$storeId',
        'storeEmoji': st?['emoji'] ?? '🏪',
        'storeCategory': st?['category'] ?? '',
        'storeBg': st?['backgroundImage'] ?? '',
        'lastBody': lastRow?['body'] ?? '',
        'lastKind': lastRow?['kind'] ?? 'text',
        'lastAt': lastRow?['createdAt'] ?? '',
        'unread': (r['unread'] as int?) ?? 0,
      });
    }
    return out;
  }

  // ==================== الرصيد المستحق للتاجر ====================
  // v16.9.14: الملخص والبنود والتسوية تُجلب من MySQL — الخادم مصدر الحقيقة
  // للرصيد المستحق، والبنود تُدمج في الكاش المحلي للعرض الأوفلاين.

  Future<Map<String, Object?>> merchantPendingSummary(int merchantUserId) async {
    try {
      final res = await _srv(Endpoints.financePendingSummary);
      if (res != null && res['totals'] is Map) {
        final t = <String, int>{};
        for (final e in ((res['totals'] as Map).entries)) {
          t[e.key.toString()] = _minor(e.value.toString());
        }
        await _syncPendingItems(merchantUserId);
        return {
          'totals': t,
          'itemsCount': ((res['itemsCount'] ?? 0) as num).toInt(),
        };
      }
    } catch (_) {}
    return _pendingSummaryLocal(merchantUserId);
  }

  /// القراءة المحلية (أوفلاين/ضيف) — مفصولة لتجنب تداخل المعاملات
  Future<Map<String, Object?>> _pendingSummaryLocal(int merchantUserId) async {
    final d = await db;
    return d.transaction((txn) => pendingSummaryInTx(txn, merchantUserId));
  }

  /// مزامنة بنود الرصيد المستحق من الخادم إلى الكاش المحلي
  Future<void> _syncPendingItems(int merchantUserId) async {
    try {
      final d = await db;
      final res = await _srv(Endpoints.financePendingItems);
      if (res == null || res['items'] is! List) return;
      for (final item in (res['items'] as List)) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final rid = (m['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        final data = <String, Object?>{
          'merchantUserId': merchantUserId,
          'storeId': 0, // معرف متجر خادمي — العرض بالوصف فقط
          'orderId': null,
          'orderCode': (m['orderRef'] ?? '').toString(),
          'amount': _minor((m['amount'] ?? '0').toString()),
          'currency': (m['currency'] ?? 'YER').toString(),
          'kind': (m['kind'] ?? 'CREDIT').toString(),
          'sourceLabel': (m['sourceLabel'] ?? '').toString(),
          'status': (m['status'] ?? 'PENDING').toString(),
          'settledAt': m['settledAt']?.toString(),
          'createdAt': (m['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
          'remoteId': rid,
          'ownerUserId': merchantUserId,
        };
        final existing = await d.query('merchant_pending', where: 'remoteId = ? AND merchantUserId = ?', whereArgs: [rid, merchantUserId]);
        if (existing.isEmpty) {
          await d.insert('merchant_pending', data);
        } else {
          await d.update('merchant_pending', data, where: 'id = ?', whereArgs: [existing.first['id']]);
        }
      }
    } catch (_) {}
  }

  Future<List<MerchantPendingItem>> merchantPendingItems(int merchantUserId, {int limit = 60}) async {
    await _syncPendingItems(merchantUserId);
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
    final summary = await merchantPendingSummary(merchantUserId);
    final totals = Map<String, int>.from((summary['totals'] ?? {}) as Map);
    final available = totals[currency] ?? 0;
    if (available <= 0) return OpResult(false, 'لا يوجد رصيد مستحق بعملة $currency');
    final settleAmount = amount == null || amount <= 0 || amount >= available ? available : amount;
    if (settleAmount > available) return OpResult(false, 'المطلوب أكبر من المستحق — المتاح ${Money.fmt(available, withSymbol: true, cur: currency)}');

    // v16.9.14: الخادم أولاً — التسوية قيد مزدوج حقيقي في MySQL من 2110 إلى جيب التاجر
    try {
      final spid = await _serverPocketIdByCurrency(currency);
      if (spid != null) {
        final res = await _srvPost(Endpoints.financePendingSettle, {
          'currency': currency,
          'pocketId': spid,
          if (settleAmount != available) 'amount': _majorStr(settleAmount),
        });
        if (res != null) {
          // المرآة المحلية — إيداع في الجيب المحلي بنفس العملة إن وجد
          await d.transaction((txn) async {
            final pocket = await eng.mainPocket(txn, merchantUserId);
            if (pocket.currency == currency) {
              await Ledger.movePocket(txn, pocket.id, settleAmount);
              await Ledger.entry(txn,
                  opType: Ops.merchantPendingSettle,
                  note: 'تسوية الرصيد المستحق — ${Money.fmt(settleAmount, withSymbol: true, cur: currency)} إلى جيبك — قيد الخادم ${res['entryNumber'] ?? ''}',
                  currency: currency,
                  amount: settleAmount,
                  actorId: merchantUserId,
                  refType: 'MERCHANT_PENDING',
                  lines: [
                    (Acct.merchantPending, 'DEBIT', settleAmount),
                    (Acct.clientCash, 'CREDIT', settleAmount),
                  ]);
            }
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
          });
          return OpResult(true, 'سُوّي ${Money.fmt(settleAmount, withSymbol: true, cur: currency)} وأُودعت في جيبك — محفوظ في قاعدة بيانات المنصة', data: {
            'settled': settleAmount,
            'currency': currency,
          });
        }
      }
    } on _ServerBizError catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      // انقطاع — التنفيذ المحلي
    }

    return d.transaction((txn) async {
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
