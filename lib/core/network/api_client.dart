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

  /// تهيئة العميل الوحيد بخيارات مخصصة قبل أول استخدام.
  /// إصلاح تدقيق A2: ربط معالج 401 — يجب استدعاؤها قبل أي طلب شبكي
  /// (تُستدعى من مُنشئ AppState قبل bootstrap).
  static void configure({void Function()? onUnauthorized}) {
    if (_instance == null) {
      _instance = ApiClient(onUnauthorized: onUnauthorized);
    }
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
          requestHeader: true,
          requestBody: true,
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
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        _normalizePath(path),
        queryParameters: queryParameters,
        options: options,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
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
    try {
      final res = await _dio.delete<Map<String, dynamic>>(
        _normalizePath(path),
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return _unwrapResponse(res);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// فك تغليف الاستجابة والتحقق من صحتها ({ "ok": true })
  Map<String, dynamic> _unwrapResponse(Response<Map<String, dynamic>> response) {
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
