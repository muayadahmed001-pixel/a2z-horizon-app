import 'package:flutter/foundation.dart';

/// إعدادات الاتصال بالخادم والبيئة
class ApiConfig {
  /// قراءة العنوان الأساسي للـ API من متغيرات البناء أو استنتاجه حسب المنصة
  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) {
      return fromEnv.endsWith('/') ? fromEnv.substring(0, fromEnv.length - 1) : fromEnv;
    }

    if (kIsWeb) {
      return 'http://localhost:3000/api';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        // محاكي أندرويد يستخدم 10.0.2.2 للوصول إلى localhost على جهاز المضيف
        return 'http://10.0.2.2:3000/api';
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      default:
        return 'http://localhost:3000/api';
    }
  }

  // المهل الزمنية للشبكة
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
  static const Duration sendTimeout = Duration(seconds: 15);

  // مفاتيح التخزين المحلي في SharedPreferences
  static const String tokenKey = 'auth_token';
  static const String sessionUserIdKey = 'sessionUserId';
  static const String userRoleKey = 'user_role';
}
