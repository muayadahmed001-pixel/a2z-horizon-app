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

  /// خادم متاح؟ (للعرض في الواجهة — راقب هذا المتغير)
  static final ValueNotifier<bool> serverOnline = ValueNotifier<bool>(true);

  static void markServerOffline() {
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
      case DioExceptionType.connectionError:
        markServerOffline();
        break;
      default:
        break;
    }
  }

  /// تهيئة العميل الوحيد بخيارات مخصصة قبل أول استخدام.
  /// إصلاح تدقيق A2: ربط معالج 401 — يجب استدعاؤها قبل أي طلب شبكي
  /// (تُستدعى من مُنشئ AppState قبل bootstrap).
  static void configure({void Function()? onUnauthorized}) {
    _instance ??= ApiClient(onUnauthorized: onUnauthorized);
  }

  ApiClient({
    String? baseUrl,
    void Function()? onUnauthorized,
    Dio? customDio,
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

    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          // لا نطبع ترويسات الطلب (تحوي Bearer token) ولا جسم الطلب (يحوي
          // كلمات المرور) — تسريب أوراق اعتماد في سجلات التصحيح.
          requestHeader: false,
          requestBody: false,
          responseHeader: false,
          responseBody: true,
          error: true,
          logPrint: (obj) => debugPrint('[DIO] $obj'),
        ),
      );
    }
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
      final res = await _dio.get<Map<String, dynamic>>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: options,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw ApiException.fromDio(e);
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

      final res = await _dio.post<Map<String, dynamic>>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: opt,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw ApiException.fromDio(e);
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

      final res = await _dio.put<Map<String, dynamic>>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: opt,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw ApiException.fromDio(e);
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
      final res = await _dio.delete<Map<String, dynamic>>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      _recordNetworkOutcome(e);
      throw ApiException.fromDio(e);
    }
  }

  /// فك تغليف الاستجابة والتحقق من صحتها ({ "ok": true })
  Map<String, dynamic> _unwrapResponse(Response<Map<String, dynamic>> response) {
    // أي استجابة فعلية من الخادم تعني أنه متاح — أعد تفعيل المسار السحابي
    if (isServerSuspectedOffline) markServerOnline();
    final body = response.data;
    if (body == null) {
      throw ApiException('استجابة فارغة من الخادم', statusCode: response.statusCode);
    }

    if (body['ok'] == false) {
      final errorMsg = body['error']?.toString() ??
          body['message']?.toString() ??
          'حدث خطأ في معالجة الطلب على الخادم';
      throw ApiException(errorMsg, statusCode: response.statusCode, rawData: body);
    }

    return body;
  }
}
