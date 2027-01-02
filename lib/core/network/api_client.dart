import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'auth_interceptor.dart';

/// عميل الـ API المركزي الموحد لتطبيقات A2Z
class ApiClient {
  late final Dio _dio;

  static ApiClient? _instance;
  static ApiClient get instance => _instance ??= ApiClient();

  // ===== قاطع الدائرة (Circuit Breaker) =====
  // المشكلة: عند انقطاع الخادم كان كل زر ينتظر مهلة الاتصال كاملة (15 ثانية)
  // ثم يسقط للمحرك المحلي بصمت — يبدو التطبيق «مجمّداً» والأزرار «ميتة».
  // الحل: بعد فشل اتصال حقيقي (لا استجابة) نتوقف عن محاولة الخادم لمدة قصيرة
  // ونسقط فوراً للمحرك المحلي، ثم نعيد المحاولة تلقائياً بعد انتهاء النافذة.
  static const Duration _offlineWindow = Duration(seconds: 45);
  static DateTime _offlineUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// true عندما نعتقد أن الخادم غير متاح (خلال نافذة ما بعد فشل اتصال)
  static bool get isServerSuspectedOffline => DateTime.now().isBefore(_offlineUntil);

  /// سبب آخر فشل للخادم — يعرضه شريط «وضع عدم الاتصال» ليخبر المستخدم
  /// «لماذا» نعمل على بيانات الجهاز (انقطاع شبكة؟ حماية استضافة؟ مهلة؟)
  /// تشخيص 04/12: التطبيق كان يسقط للأوفلاين بصمت بلا أي تفسير للسبب.
  static String? lastServerFailureReason;

  /// خادم متاح؟ (للعرض في الواجهة — راقب هذا المتغير)
  static final ValueNotifier<bool> serverOnline = ValueNotifier<bool>(true);

  static void markServerOffline({String? reason}) {
    if (reason != null && reason.isNotEmpty) lastServerFailureReason = reason;
    _offlineUntil = DateTime.now().add(_offlineWindow);
    if (serverOnline.value) serverOnline.value = false;
  }

  static void markServerOnline() {
    _offlineUntil = DateTime.fromMillisecondsSinceEpoch(0);
    if (!serverOnline.value) serverOnline.value = true;
  }

  /// فحص سريع قبل أي طلب: إن كنا في نافذة «الخادم معطل» نفشل فوراً برسالة
  /// الشبكة نفسها (statusCode == null) حتى تلتقطها مسارات السقوط المحلية.
  void _assertServerReachable() {
    if (isServerSuspectedOffline) {
      throw const ApiException('تعذر الاتصال بالخادم — يعمل التطبيق الآن بالوضع المحلي');
    }
  }

  void _recordNetworkOutcome(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        markServerOffline(reason: 'انتهت مهلة الاتصال بالخادم — الخادم أو الشبكة لا تستجيب');
        break;
      case DioExceptionType.connectionError:
        markServerOffline(reason: 'تعذر فتح اتصال بالخادم — تحقق من الإنترنت أو من حجب الوصول للدومين');
        break;
      default:
        break;
    }
  }

  /// كشف صفحة «فحص المتصفح» التي تُلجبها حماية الاستضافة (DDoS/Web Shield) —
  /// هي صفحة HTML تتطلب JavaScript، والتطبيق ليس متصفحاً فلا يمكنه اجتيازها،
  /// فيصل كل طلب بصفحة فحص بدل JSON وتُتفسر كفشل اتصال صامت.
  /// التشخيص 04/12 على a2z.durra-abhar.com: النقاط المالية تعيد هذه الصفحة.
  static const String _hostingShieldHint =
      'حماية الاستضافة تحجب التطبيق (صفحة «فحص المتصفح» بدل الـ API) — '
      'عطّل «التحقق من المتصفح / Web Shield / DDoS Protection» على الدومين '
      'من لوحة الاستضافة أو اسمح بمسار /api/*';

  ApiException? _htmlBlockError(dynamic data) {
    if (data is! String) return null;
    final s = data.toLowerCase();
    if (s.contains('checking your browser') ||
        s.contains('checking if the site connection') ||
        (s.contains('enable javascript') && s.contains('<!doctype html')) ||
        s.contains('just a moment')) {
      // الخادم يستجيب فعلاً لكن الحماية تحجب الـ API — أوفلاين بسبب محدد
      markServerOffline(reason: _hostingShieldHint);
      return ApiException(_hostingShieldHint, statusCode: 503);
    }
    return null;
  }

  /// إثراء خطأ Dio: صفحة الفحص قد تصل مع كود غير 2xx (503/429) فتُرفض
  /// بـ validateStatus الافتراضي وتصل هنا كـ DioException.badResponse
  /// بدل الوصول إلى _unwrapResponse — نكشفها هنا أيضاً قبل التعميم.
  ApiException _enhanceDioError(DioException e) {
    final block = _htmlBlockError(e.response?.data);
    if (block != null) return block;
    return ApiException.fromDio(e);
  }

  /// تهيئة العميل الوحيد بخيارات مخصصة قبل أول استخدام.
  /// إصلاح تدقيق A2: ربط معالج 401 — يجب استدعاؤها قبل أي طلب شبكي
  /// (تُستدعى من مُنشئ AppState قبل bootstrap).
  static void configure({void Function()? onUnauthorized}) {
    _instance ??= ApiClient(onUnauthorized: onUnauthorized);
  }

  /// للاختبارات فقط: حقن عميل معدّ مسبقاً (مسار خادم اختبار أو وضع عدم
  /// اتصال) قبل أول استخدام — يُستدعى قبل إنشاء AppState.
  @visibleForTesting
  static void injectForTest(ApiClient client) => _instance = client;

  /// للاختبارات فقط: يفرّغ العميل الوحيد ليُبنى من جديد عند أول استخدام —
  /// يُستدعى قبل إنشاء AppState ليُنشئه المُنشئ الحقيقي (بمعالج 401 الحقيقي).
  @visibleForTesting
  static void resetForTest() => _instance = null;

  /// للاختبارات فقط: يُستدعى بعد تجهيز Dio الافتراضي ومعترضاته — يتيح
  /// توجيه العميل إلى خادم اختبار محلي أو محاكاة انقطاع الشبكة مع الإبقاء
  /// على معالج 401 والترويسات الحقيقية. null في التشغيل العادي.
  @visibleForTesting
  static void Function(Dio dio)? testDioSetup;

  /// العنوان الأساسي المفعّل للعميل — يقرأه كاشف إصدار الخادم ليسأل
  /// الخادم نفسه الذي يتحدث إليه التطبيق.
  String get baseUrl => _dio.options.baseUrl;

  ApiClient({
    String? baseUrl,
    void Function()? onUnauthorized,
    Dio? customDio,
    bool debugLogging = kDebugMode,
  }) {
    if (customDio != null) {
      _dio = customDio;
      return;
    }

    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl ?? ApiConfig.baseUrl,
        connectTimeout: ApiConfig.connectTimeout,
        receiveTimeout: ApiConfig.receiveTimeout,
        sendTimeout: ApiConfig.sendTimeout,
        responseType: ResponseType.json,
      ),
    );

    _dio.interceptors.add(AuthInterceptor(onUnauthorized: onUnauthorized));

    // v16.46.5 (QA r2 — مشترك): أي استجابة 2xx عبر أي مسار في هذا العميل
    // تعني أن الخادم متاح فعلاً — نُصفّر نافذة الأوفلاين فوراً (كان
    // التصفير في _unwrapResponse وحدها يغطي get/post/put/delete فقط،
    // وأي مسار مستقبلي يترك الشريط «وضع عدم الاتصال» عالقاً رغم استجابات 200).
    _dio.interceptors.add(const _OnlineOn2xxInterceptor());

    if (debugLogging) {
      _dio.interceptors.add(
        LogInterceptor(
          // لا نطبع ترويسات الطلب (تحوي Bearer token) ولا جسم الطلب (يحوي
          // كلمات المرور) — تسريب أوراق اعتماد في سجلات التصحيح.
          requestHeader: false,
          requestBody: false,
          responseHeader: false,
          responseBody: false,
          error: true,
          logPrint: (obj) => debugPrint('[DIO] $obj'),
        ),
      );
    }
    testDioSetup?.call(_dio);
  }

  /// توليد مفتاح idempotency فريد
  static String generateIdempotencyKey() => AuthInterceptor.generateIdempotencyKey();

  /// تسوية وتوحيد مسار الـ API لمنع تكرار /api/
  String _normalizePath(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('/api/')) return path.substring(4);
    if (!path.startsWith('/')) return '/$path';
    return path;
  }

  /// طلب GET
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    _assertServerReachable();
    try {
      final res = await _dio.get<dynamic>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: options,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw _enhanceDioError(e);
    }
  }

  /// طلب POST مع دعم تمرير مفتاح Idempotency اختياري لإعادة المحاولة المحددة
  Future<Map<String, dynamic>> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    String? idempotencyKey,
  }) async {
    _assertServerReachable();
    try {
      var opt = options ?? Options();
      if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
        opt = opt.copyWith(
          headers: {
            ...?opt.headers,
            'X-Idempotency-Key': idempotencyKey,
          },
        );
      }

      final res = await _dio.post<dynamic>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: opt,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw _enhanceDioError(e);
    }
  }

  /// طلب PUT
  Future<Map<String, dynamic>> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    String? idempotencyKey,
  }) async {
    _assertServerReachable();
    try {
      var opt = options ?? Options();
      if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
        opt = opt.copyWith(
          headers: {
            ...?opt.headers,
            'X-Idempotency-Key': idempotencyKey,
          },
        );
      }

      final res = await _dio.put<dynamic>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: opt,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw _enhanceDioError(e);
    }
  }

  /// طلب DELETE
  Future<Map<String, dynamic>> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    _assertServerReachable();
    try {
      final res = await _dio.delete<dynamic>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw _enhanceDioError(e);
    }
  }

  /// فك تغليف الاستجابة والتحقق من صحتها ({ "ok": true })
  Map<String, dynamic> _unwrapResponse(Response<dynamic> response) {
    // أي استجابة فعلية من الخادم تعني أنه متاح — أعد تفعيل المسار السحابي
    if (isServerSuspectedOffline) markServerOnline();
    final body = response.data;
    if (body == null) {
      throw ApiException('استجابة فارغة من الخادم', statusCode: response.statusCode);
    }

    // جسم غير خرائطية = HTML/نص خام: صفحة فحص المتصفح أو استجابة تالفة
    if (body is! Map) {
      final block = _htmlBlockError(body);
      if (block != null) throw block;
      throw ApiException(
        'استجابة غير متوقعة من الخادم (${body.runtimeType} بدل JSON)',
        statusCode: response.statusCode,
      );
    }

    if (body['ok'] == false) {
      final errorMsg = body['error']?.toString() ??
          body['message']?.toString() ??
          'حدث خطأ في معالجة الطلب على الخادم';
      throw ApiException(errorMsg, statusCode: response.statusCode, rawData: body);
    }

    return Map<String, dynamic>.from(body);
  }
}

/// v16.46.5 (QA r2 — مشترك): معترض «الخادم متاح» — أي استجابة 2xx عبر
/// العميل المركزي (أي مسار، لا get/post/put/delete فقط) تُصفّر نافذة
/// الأوفلاين فوراً وتُعيد شريط «وضع عدم الاتصال» إلى حالته الطبيعية.
/// استجابة HTTP فعلية = الخادم يتنفس مهما كان جسمها.
class _OnlineOn2xxInterceptor extends Interceptor {
  const _OnlineOn2xxInterceptor();

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final code = response.statusCode ?? 0;
    if (code >= 200 && code < 300) ApiClient.markServerOnline();
    handler.next(response);
  }
}
