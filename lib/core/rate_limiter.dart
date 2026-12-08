// ============================================================
// A2Z HORIZON — محدد معدل الطلبات (Rate Limiting) — v16.9
//
// آلية ون كاش: ملف تكوين rate_limits.json يضبط مهلة كل عملية
// (cooldown بالمللي ثانية) — مثال: استعلام الرصيد كل 10 ثوانٍ.
// التنفيذ محلي بلا خادم: يحمي المستخدم من النقر المكرر العشوائي
// ويقلل الحمل على المحرك المحلي والخادم معاً.
// ============================================================
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

class RateLimiter {
  RateLimiter._();

  static Map<String, int> _limits = const {};
  static final Map<String, DateTime> _lastRun = {};

  /// تحميل الحدود من ملف التكوين المرفق — يُستدعى مرة عند الإقلاع
  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('assets/rate_limits.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _limits = decoded.map((k, v) => MapEntry(k.toLowerCase(), (v is num) ? v.toInt() : 0));
      }
    } catch (_) {
      _limits = const {};
    }
  }

  static const Map<String, int> _defaults = {
    'balance_query': 10000,
    'transfer': 3000,
    'topup_request': 20000,
    'bill_payment': 3000,
    'voucher_create': 30000,
    'sms_offline': 60000,
    'cash_code_create': 30000,
    'sada_create': 20000,
  };

  static int cooldownOf(String action) {
    final key = action.toLowerCase();
    return _limits[key] ?? _defaults[key] ?? 0;
  }

  /// مسموح الآن؟ — يعيد true ويسجل الوقت إن كانت المهلة قد انقضت
  static bool allow(String action) {
    final cd = cooldownOf(action);
    if (cd <= 0) return true;
    final key = action.toLowerCase();
    final last = _lastRun[key];
    final now = DateTime.now();
    if (last != null && now.difference(last).inMilliseconds < cd) return false;
    _lastRun[key] = now;
    return true;
  }

  /// الثواني المتبقية قبل السماح (للعرض في الواجهة)
  static int remainingSeconds(String action) {
    final cd = cooldownOf(action);
    final last = _lastRun[action.toLowerCase()];
    if (cd <= 0 || last == null) return 0;
    final remainMs = cd - DateTime.now().difference(last).inMilliseconds;
    return remainMs > 0 ? (remainMs / 1000).ceil() : 0;
  }

  static void reset([String? action]) {
    if (action == null) {
      _lastRun.clear();
    } else {
      _lastRun.remove(action.toLowerCase());
    }
  }
}
