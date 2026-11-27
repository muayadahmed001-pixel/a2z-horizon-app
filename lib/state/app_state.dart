// ============================================================
// A2Z HORIZON — حالة التطبيق (الجلسة + السلة + الإشعارات + التحديث)
// متكامل مع الواجهة الخلفية Next.js REST API عبر ApiClient
// ============================================================
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../core/network/api_client.dart';
import '../core/network/api_config.dart';
import '../core/network/api_exception.dart';
import '../core/network/endpoints.dart';
import '../data/db.dart';
import '../data/engine.dart';
import '../data/engine_orders.dart';
import '../data/models.dart';
import '../data/repos.dart';
import '../data/seed.dart';

class AppState extends ChangeNotifier {
  final Engine eng;
  final OrderEngine orders;
  final Repo repo;

  User? me;
  List<Map<String, String>> demoAccounts = [];
  int unread = 0;
  int cartCount = 0;
  bool seeding = true;

  String activePortal = 'client';
  List<String> availablePortals = ['client'];
  bool vpnRequired = false;
  bool vpnAcknowledged = false;

  // إصلاح زر الثيم: وضع ليلي حقيقي بحالة مركزية وحفظ دائم
  bool isNight = false;

  String activePocketCurrency = 'YER';
  int activePocketIndex = 0;

  List<Pocket> userPockets = [];
  Map<String, dynamic>? userWallet;

  void setActivePocketCurrency(String cur, {int index = 0}) {
    activePocketCurrency = cur;
    activePocketIndex = index;
    notifyListeners();
  }

  AppState()
      : eng = Engine(Db.instance),
        orders = OrderEngine(Engine(Db.instance)),
        repo = Repo(Db.instance) {
    // إصلاح تدقيق A2: ربط معالج 401 — انتهاء الجلسة على الخادم يفرغ الحالة المحلية فوراً
    ApiClient.configure(onUnauthorized: _handleUnauthorized);
  }

  /// معالجة 401 من الخادم: تفريغ الجلسة بدون استدعاء الخادم (تجنّب حلقة 401).
  /// حارس me == null يمنع التدخل أثناء فشل تسجيل دخول جديد (الخادم يرجع 401 عند كلمة مرور خاطئة).
  void _handleUnauthorized() {
    if (me == null) return;
    me = null;
    userPockets = [];
    userWallet = null;
    activePortal = 'client';
    availablePortals = ['client'];
    vpnAcknowledged = false;
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove(ApiConfig.tokenKey);
      prefs.remove(ApiConfig.sessionUserIdKey);
    });
    notifyListeners();
  }

  /// تحويل بيانات المستخدم القادمة من الـ API إلى نموذج User
  User _parseUser(Map<String, dynamic> m) {
    final rawId = m['id'];
    int parsedId;
    if (rawId is int) {
      parsedId = rawId;
    } else if (rawId is String) {
      parsedId = int.tryParse(rawId) ?? rawId.hashCode.abs();
    } else {
      parsedId = 1;
    }

    return User(
      id: parsedId,
      username: (m['username'] ?? m['phone'] ?? '').toString(),
      phone: (m['phone'] ?? '').toString(),
      name: (m['fullName'] ?? m['name'] ?? '').toString(),
      role: (m['role'] ?? Roles.client).toString(),
      status: (m['status'] ?? 'ACTIVE').toString(),
      kyc: (m['kycStatus'] ?? m['kyc'] ?? 'UNVERIFIED').toString(),
      country: (m['countryCode'] ?? m['country'] ?? 'YE').toString(),
      avatar: (m['avatar'] ?? '👤').toString(),
      createdAt: (m['createdAt'] ?? '').toString(),
      kycDocumentRef: m['kycDocumentRef']?.toString(),
      kycReviewedAt: m['kycReviewedAt']?.toString(),
      kycRejectionReason: m['kycRejectionReason']?.toString(),
      kycSubmittedAt: m['kycSubmittedAt']?.toString(),
      isFamilyRestricted: m['isFamilyRestricted'] == true || m['isFamilyRestricted'] == 1,
      familyHeadId: m['familyHeadId'] is int ? m['familyHeadId'] as int : null,
    );
  }

  /// تحويل بيانات الجيب القادمة من Next.js API إلى نموذج Pocket
  Pocket _parsePocket(Map<String, dynamic> m) {
    final rawId = m['id'];
    int parsedId;
    if (rawId is int) {
      parsedId = rawId;
    } else if (rawId is String) {
      parsedId = int.tryParse(rawId) ?? rawId.hashCode.abs();
    } else {
      parsedId = 0;
    }

    int numVal = 1;
    if (m['number'] is int) {
      numVal = m['number'] as int;
    } else if (m['pocketNumber'] is String) {
      final pStr = m['pocketNumber'] as String;
      final digit = RegExp(r'\d+').firstMatch(pStr);
      if (digit != null) numVal = int.tryParse(digit.group(0)!) ?? 1;
    }

    int balVal = 0;
    if (m['cashBalance'] != null) {
      balVal = Money.parse(m['cashBalance'].toString());
    } else if (m['balance'] != null) {
      balVal = m['balance'] is int ? m['balance'] as int : Money.parse(m['balance'].toString());
    }

    return Pocket(
      id: parsedId,
      userId: me?.id ?? 0,
      number: numVal,
      currency: m['currency'] as String?,
      balance: balVal < 0 ? 0 : balVal,
    );
  }

  /// تحويل بيانات الطلب من الـ API إلى نموذج Order
  Order _parseOrder(Map<String, dynamic> m) {
    final rawId = m['id'];
    int parsedId;
    if (rawId is int) {
      parsedId = rawId;
    } else if (rawId is String) {
      parsedId = int.tryParse(rawId) ?? rawId.hashCode.abs();
    } else {
      parsedId = 0;
    }

    int totalMinor = 0;
    if (m['total'] is int) {
      totalMinor = m['total'] as int;
    } else if (m['total'] != null) {
      totalMinor = Money.parse(m['total'].toString());
    }

    int feeMinor = 0;
    if (m['deliveryFee'] is int) {
      feeMinor = m['deliveryFee'] as int;
    } else if (m['deliveryFee'] != null) {
      feeMinor = Money.parse(m['deliveryFee'].toString());
    }

    return Order(
      id: parsedId,
      code: (m['orderNumber'] ?? m['code'] ?? '').toString(),
      customerId: me?.id ?? 0,
      storeId: m['storeId'] is int ? m['storeId'] as int : 0,
      merchantId: m['merchantId'] is int ? m['merchantId'] as int : 0,
      riderId: m['riderId'] as int?,
      total: totalMinor < 0 ? 0 : totalMinor,
      deliveryFee: feeMinor < 0 ? 0 : feeMinor,
      commission: (m['commission'] ?? 0) as int,
      currency: (m['currency'] ?? 'YER').toString(),
      paymentMethod: (m['paymentMethod'] ?? 'WALLET').toString(),
      status: (m['status'] ?? 'PENDING').toString(),
      stage: (m['stage'] ?? m['status'] ?? 'PENDING').toString(),
      deliveryPin: (m['deliveryPin'] ?? '1234').toString(),
      orderType: (m['orderType'] ?? 'DELIVERY').toString(),
      tableNumber: m['tableNumber'] as int?,
      clientRating: m['clientRating'] != null ? (m['clientRating'] as num).toDouble() : null,
      clientReview: m['clientReview'] as String?,
      pickedUpAt: m['pickedUpAt'] as String?,
      address: (m['address'] ?? '').toString(),
      note: (m['note'] ?? '').toString(),
      createdAt: (m['createdAt'] ?? '').toString(),
      updatedAt: (m['updatedAt'] ?? m['createdAt'] ?? '').toString(),
    );
  }

  /// استعادة الجلسة بالـ Token أو بالمعرف المحلي
  Future<void> bootstrap() async {
    demoAccounts = await Seed.run(Db.instance);
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(ApiConfig.tokenKey);

    // إصلاح زر الثيم: استرجاع الوضع الليلي المحفوظ قبل أي عرض
    isNight = prefs.getBool('a2z_night_mode') ?? false;

    if (token != null && token.isNotEmpty) {
      try {
        final res = await ApiClient.instance.get(Endpoints.me);
        if (res['ok'] == true && res['user'] != null) {
          final uMap = res['user'] as Map<String, dynamic>;
          me = _parseUser(uMap);
          await refresh();
        }
      } catch (e) {
        debugPrint('Session restore from token failed: $e');
        final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
        if (savedId != null) {
          try {
            final u = await repo.user(savedId);
            if (u.isActive) {
              me = u;
              await refresh();
            }
          } catch (_) {}
        }
      }
    } else {
      final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
      if (savedId != null) {
        try {
          final u = await repo.user(savedId);
          if (u.isActive) {
            me = u;
            await refresh();
          }
        } catch (_) {}
      }
    }
    seeding = false;
    notifyListeners();
  }

  /// إصلاح زر الثيم: تبديل حقيقي محفوظ — يطبق عبر themeMode في MaterialApp
  void toggleTheme() {
    isNight = !isNight;
    SharedPreferences.getInstance().then((p) => p.setBool('a2z_night_mode', isNight));
    notifyListeners();
  }

  /// تسجيل الدخول عبر Next.js API مع حفظ JWT
  Future<OpResult> login(String phone, String password) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.login,
        data: {
          'identifier': phone,
          'password': password,
        },
      );

      if (res['ok'] == true) {
        if (res['needsOtp'] == true) {
          return OpResult(true, 'يرجى إدخال رمز التحقق', data: {'needsOtp': true});
        }

        final token = res['token']?.toString();
        if (token != null && token.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(ApiConfig.tokenKey, token);

          try {
            final meRes = await ApiClient.instance.get(Endpoints.me);
            if (meRes['ok'] == true && meRes['user'] != null) {
              me = _parseUser(meRes['user'] as Map<String, dynamic>);
              await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
              await refresh();
              notifyListeners();
              return OpResult(true, 'تم تسجيل الدخول بنجاح', data: {'token': token, 'user': meRes['user']});
            }
          } catch (_) {
            me = User(
              id: 1,
              username: phone,
              phone: phone,
              name: res['fullName']?.toString() ?? 'المستخدم',
              role: res['role']?.toString() ?? Roles.client,
              status: 'ACTIVE',
              kyc: 'UNVERIFIED',
              country: 'YE',
              avatar: '👤',
              createdAt: DateTime.now().toIso8601String(),
            );
            await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
            await refresh();
            notifyListeners();
            return OpResult(true, 'تم تسجيل الدخول بنجاح', data: {'token': token});
          }
        }
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل تسجيل الدخول');
    } on ApiException catch (e) {
      if (e.message.contains('تعذر الاتصال') || e.message.contains('مهلة')) {
        final localRes = await eng.login(phone, password);
        if (localRes.ok) {
          me = User.fromMap(localRes.data['user'] as Map<String, Object?>);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
          await refresh();
          notifyListeners();
          return localRes;
        }
      }
      return OpResult(false, e.message);
    } catch (e) {
      try {
        final localRes = await eng.login(phone, password);
        if (localRes.ok) {
          me = User.fromMap(localRes.data['user'] as Map<String, Object?>);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
          await refresh();
          notifyListeners();
          return localRes;
        }
      } catch (_) {}
      return OpResult(false, 'حدث خطأ في الاتصال بالخادم: $e');
    }
  }

  /// التحقق من OTP عبر Next.js API وحفظ JWT
  Future<OpResult> verifyOtp(String phone, String otp) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.verifyOtp,
        data: {'phone': phone, 'otp': otp},
      );

      if (res['ok'] == true) {
        final token = res['token']?.toString();
        if (token != null && token.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(ApiConfig.tokenKey, token);

          final meRes = await ApiClient.instance.get(Endpoints.me);
          if (meRes['ok'] == true && meRes['user'] != null) {
            me = _parseUser(meRes['user'] as Map<String, dynamic>);
            await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
            await refresh();
            notifyListeners();
            return OpResult(true, 'تم التحقق بنجاح', data: {'token': token, 'user': meRes['user']});
          }
        }
        return OpResult(true, 'تم التحقق بنجاح');
      }
      return OpResult(false, res['error']?.toString() ?? 'رمز التحقق غير صحيح');
    } on ApiException catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'حدث خطأ أثناء التحقق: $e');
    }
  }

  /// تسجيل مستخدم جديد
  Future<OpResult> register({
    required String phone,
    required String password,
    required String fullName,
    required String countryCode,
  }) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.register,
        data: {
          'phone': phone,
          'password': password,
          'fullName': fullName,
          'countryCode': countryCode,
        },
      );
      if (res['ok'] == true) {
        return OpResult(true, 'تم إرسال رمز التحقق بنجاح', data: res);
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل إنشاء الحساب');
    } on ApiException catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      try {
        final r = await eng.register(
          name: fullName,
          username: 'u_$phone',
          phone: phone,
          password: password,
          asMerchant: false,
          country: countryCode,
        );
        return r;
      } catch (_) {}
      return OpResult(false, 'حدث خطأ أثناء التسجيل: $e');
    }
  }

  /// تسجيل الخروج وحذف التوكن
  Future<void> logout() async {
    try {
      await ApiClient.instance.post(Endpoints.logout);
    } catch (_) {}
    _handleUnauthorized();
  }

  void setPortal(String p) {
    if (availablePortals.contains(p)) {
      activePortal = p;
      notifyListeners();
    }
  }

  void acknowledgeVpn() {
    vpnAcknowledged = true;
    notifyListeners();
  }

  /// جلب الجيوب الحية من GET /api/wallet/pockets
  Future<List<Pocket>> fetchPockets() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.walletPockets);
      if (res['ok'] == true && res['wallet']?['pockets'] != null) {
        userWallet = res['wallet'] as Map<String, dynamic>;
        final rawPockets = res['wallet']['pockets'] as List;
        final list = <Pocket>[];
        for (final p in rawPockets) {
          final pm = p as Map<String, dynamic>;
          list.add(_parsePocket(pm));
        }
        userPockets = list;
        return list;
      }
    } catch (e) {
      debugPrint('ApiClient fetchPockets error: $e');
      if (me != null) {
        try {
          userPockets = await repo.pockets(me!.id);
          return userPockets;
        } catch (_) {}
      }
    }
    return userPockets;
  }

  /// تبديل عملة الجيب عبر POST /api/wallet/switch-currency
  Future<OpResult> switchPocketCurrency({
    required String pocketId,
    required String targetCurrency,
  }) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.switchCurrency,
        data: {
          'pocketId': pocketId,
          'currency': targetCurrency,
        },
      );
      if (res['ok'] == true) {
        await refresh();
        return OpResult(true, 'تم تبديل العملة إلى ${res['name'] ?? targetCurrency} بنجاح', data: res);
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل تبديل العملة');
    } on ApiException catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'حدث خطأ أثناء تبديل العملة: $e');
    }
  }

  /// إتمام الطلب عبر POST /api/market/checkout (معاينة أو تنفيذ)
  Future<OpResult> checkoutOrder({
    required bool confirm,
    required String paymentMethod,
    String? pocketId,
    String? address,
    double? deliveryLat,
    double? deliveryLng,
    String? payerName,
  }) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.checkout,
        data: {
          'confirm': confirm,
          'paymentMethod': paymentMethod,
          if (pocketId != null) 'pocketId': pocketId,
          if (address != null) 'address': address,
          if (deliveryLat != null) 'deliveryLat': deliveryLat,
          if (deliveryLng != null) 'deliveryLng': deliveryLng,
          if (payerName != null) 'payerName': payerName,
        },
      );
      if (res['ok'] == true) {
        if (confirm) {
          await refresh();
        }
        return OpResult(true, confirm ? 'تم إتمام الطلب بنجاح' : 'معاينة الطلب جاهزة', data: res);
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل إتمام العملية');
    } on ApiException catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'حدث خطأ في عملية الشراء: $e');
    }
  }

  /// جلب قائمة طلباتي من GET /api/market/orders-my
  Future<List<Order>> fetchMyOrders() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.myOrders);
      if (res['ok'] == true && res['orders'] is List) {
        final list = <Order>[];
        for (final o in (res['orders'] as List)) {
          list.add(_parseOrder(o as Map<String, dynamic>));
        }
        return list;
      }
    } catch (e) {
      debugPrint('fetchMyOrders API error: $e');
      if (me != null) {
        try {
          return await repo.orders(customerId: me!.id);
        } catch (_) {}
      }
    }
    return [];
  }

  /// تحديث الحالة العامة
  Future<void> refresh() async {
    if (me == null) return;
    try {
      try {
        final meRes = await ApiClient.instance.get(Endpoints.me);
        if (meRes['ok'] == true && meRes['user'] != null) {
          final uMap = meRes['user'] as Map<String, dynamic>;
          me = _parseUser(uMap);
          if (meRes['security']?['vpnRequired'] != null) {
            vpnRequired = meRes['security']['vpnRequired'] == true;
          }
        }
      } catch (_) {
        try {
          me = await repo.user(me!.id);
          final vpnVal = await repo.setting(SettingsKeys.vpnRequired);
          vpnRequired = vpnVal == '1' || vpnVal == 'true';
        } catch (_) {}
      }

      await fetchPockets();

      try {
        unread = await repo.unreadCount(me!.id);
        if (me!.role == Roles.client) {
          cartCount = await repo.cartCount(me!.id);
        }
      } catch (_) {}

      // فحص الأدوار المتاحة
      if (me!.role == Roles.admin) {
        availablePortals = ['admin', 'client', 'merchant', 'pos', 'driver'];
        if (activePortal.isEmpty || !availablePortals.contains(activePortal)) {
          activePortal = 'admin';
        }
      } else {
        final mRoles = await repo.merchantRoles(me!.id);
        final list = <String>['client'];
        if (mRoles.any((r) => r['roleType'] == 'OWNER' || r['roleType'] == 'SUPERVISOR') || me!.role == Roles.merchant) {
          list.add('merchant');
        }
        if (mRoles.any((r) => r['roleType'] == 'CASHIER') || me!.role == Roles.cashier) {
          list.add('pos');
        }
        if (mRoles.any((r) => r['roleType'] == 'DRIVER') || me!.role == Roles.driver) {
          list.add('driver');
        }
        availablePortals = list;
        if (activePortal == 'client' || !availablePortals.contains(activePortal)) {
          if (me!.role == Roles.merchant && availablePortals.contains('merchant')) {
            activePortal = 'merchant';
          } else if (me!.role == Roles.cashier && availablePortals.contains('pos')) {
            activePortal = 'pos';
          } else if (me!.role == Roles.driver && availablePortals.contains('driver')) {
            activePortal = 'driver';
          } else if (!availablePortals.contains(activePortal)) {
            activePortal = availablePortals.first;
          }
        }
      }
    } catch (e, st) {
      debugPrint('AppState.refresh error: $e\n$st');
    }
    notifyListeners();
  }

  void bump() {
    refresh();
    notifyListeners();
  }
}
