import 'package:dio/dio.dart';

/// استثناء موحد لجميع أخطاء الشبكة والـ API مع رسائل عربية واضحة للمستخدم
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic rawData;

  const ApiException(
    this.message, {
    this.statusCode,
    this.rawData,
  });

  factory ApiException.fromDio(DioException err) {
    final status = err.response?.statusCode;
    final data = err.response?.data;

    // 1. محاولة استخراج رسالة الخطأ من استجابة الخادم
    if (data is Map<String, dynamic>) {
      final serverError = data['error']?.toString() ?? data['message']?.toString();
      if (serverError != null && serverError.trim().isNotEmpty) {
        return ApiException(
          serverError.trim(),
          statusCode: status,
          rawData: data,
        );
      }
    }

    // 2. معالجة حالات الاستجابة حسب كود HTTP إذا لم توجد رسالة مخصصة
    if (err.type == DioExceptionType.badResponse) {
      switch (status) {
        case 400:
          return ApiException('طلب غير صالح أو بيانات ناقصة', statusCode: status, rawData: data);
        case 401:
          return ApiException('يجب تسجيل الدخول أولاً أو انتهت صلاحية الجلسة', statusCode: status, rawData: data);
        case 403:
          return ApiException('ليس لديك صلاحية لتنفيذ هذه العملية', statusCode: status, rawData: data);
        case 404:
          return ApiException('المسار أو العنصر المطلوب غير موجود', statusCode: status, rawData: data);
        case 409:
          return ApiException('تعارض في العملية أو تم تنفيذها مسبقاً', statusCode: status, rawData: data);
        case 429:
          return ApiException('طلبات كثيرة جداً خلال فترة قصيرة — انتظر قليلاً ثم أعد المحاولة', statusCode: status, rawData: data);
        case 500:
        case 502:
        case 503:
          return ApiException('حدث خطأ في الخادم — أعد المحاولة لاحقاً', statusCode: status, rawData: data);
        default:
          return ApiException('فشل الطلب مع رمز استجابة ($status)', statusCode: status, rawData: data);
      }
    }

    // 3. معالجة انقطاع الاتصال وانتهاء المهل
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const ApiException('انتهت مهلة انتظار استجابة الخادم — تحقق من سرعة اتصالك وأعد المحاولة');
      case DioExceptionType.connectionError:
        return const ApiException('تعذر الاتصال بالخادم — تأكد من تشغيل الخادم واتصال الجهاز بالإنترنت');
      case DioExceptionType.cancel:
        return const ApiException('تم إلغاء الطلب');
      default:
        return ApiException(err.message ?? 'حدث خطأ غير متوقع في الاتصال');
    }
  }

  @override
  String toString() => message;
}
