import 'dart:math';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

/// معترض المصادقة والحماية: يضيف Bearer Token و X-Idempotency-Key ويتعامل مع 401
class AuthInterceptor extends Interceptor {
  final void Function()? onUnauthorized;

  AuthInterceptor({this.onUnauthorized});

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // 1. إضافة ترويسات المحتوى الافتراضية
    options.headers['Accept'] = 'application/json';
    if (options.data != null && !options.headers.containsKey('Content-Type')) {
      options.headers['Content-Type'] = 'application/json';
    }

    // 2. حقن Bearer Token إذا وجد
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(ApiConfig.tokenKey);
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    // 3. حقن X-Idempotency-Key لعمليات التعديل (POST, PUT, PATCH, DELETE) لمنع التكرار المالي
    final method = options.method.toUpperCase();
    final isMutation = ['POST', 'PUT', 'PATCH', 'DELETE'].contains(method);
    if (isMutation && !options.headers.containsKey('X-Idempotency-Key')) {
      options.headers['X-Idempotency-Key'] = generateIdempotencyKey();
    }

    return handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) {
      // 401 على مسارات الدخول/التسجيل/تغيير كلمة المرور لا يعني «انتهت الجلسة» —
      // بل بيانات خاطئة (كلمة مرور حالية غير صحيحة مثلاً). لا يجوز أن يُخرج
      // ذلك المستخدم من جلسة صالحة؛ نحصر الإخراج في المسارات المحمية فقط.
      final path = err.requestOptions.path.toLowerCase();
      final isAuthPath = path.contains('/auth/login') ||
          path.contains('/auth/verify-otp') ||
          path.contains('/auth/register') ||
          path.contains('/auth/change-password') ||
          path.contains('/auth/logout');
      if (!isAuthPath) {
        // إزالة التوكن غير الصالح من التخزين وإشعار التطبيق
        SharedPreferences.getInstance().then((prefs) {
          prefs.remove(ApiConfig.tokenKey);
        });
        onUnauthorized?.call();
      }
    }
    return handler.next(err);
  }

  /// توليد مفتاح عشوائي متوافق مع UUID v4 بطول 36 حرفاً لمنع التكرار (8–128 حرفاً)
  static String generateIdempotencyKey() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // Version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // Variant RFC 4122
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}';
  }
}
