// ============================================================
// A2Z HORIZON — التكوين المُدار من الخادم (Server-Driven Config) — v16.9
//
// آلية ون كاش الذهبية: 46 ملف JSON تحكم كل ميزة — حتى التمييز
// الموسمي (ramadan_config بثيم عيد وظرف هدية). A2Z يعتمد نفس
// المبدأ: تُحمَّل الإعدادات العامة من /settings/public عند توفر
// الخادم، وتُدمج فوق الافتراضيات المرفقة — فتُفعَّل الميزات
// واللافتات الموسمية بلا تحديث متجر ولا إصدار جديد.
// ============================================================
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../core/network/api_client.dart';
import '../core/network/endpoints.dart';

class RemoteConfig {
  RemoteConfig._();

  static RemoteConfig? _instance;
  static RemoteConfig get instance => _instance ??= RemoteConfig._();

  final Map<String, dynamic> _values = <String, dynamic>{
    // الافتراضيات المرفقة — يعدلها الخادم عند توفره
    'season': <String, dynamic>{
      'enabled': false,
      'key': '',
      'title': '',
      'message': '',
      'icon': '🎁',
    },
    'topupEnabled': true,
    'maxDevices': 3,
    'cashCodeValidityHours': 6,
    'escrowExpiryDays': 5,
    'supportWhatsApp': '+967777000000',
  };

  bool _loadedLocal = false;
  DateTime? _lastFetchAt;

  /// قراءة قيمة مع تسلسل مفاتيح «a.b»
  static T? get<T>(String path, [T? fallback]) {
    final parts = path.split('.');
    dynamic cur = instance._values;
    for (final p in parts) {
      if (cur is Map<String, dynamic> && cur.containsKey(p)) {
        cur = cur[p];
      } else {
        return fallback;
      }
    }
    if (cur is T) return cur;
    return fallback;
  }

  // ===== اختصارات الموسم =====
  static bool get seasonEnabled => get<bool>('season.enabled', false) ?? false;
  static String get seasonTitle => get<String>('season.title', '') ?? '';
  static String get seasonMessage => get<String>('season.message', '') ?? '';
  static String get seasonIcon => get<String>('season.icon', '🎁') ?? '🎁';

  static bool get topupEnabled => get<bool>('topupEnabled', true) ?? true;
  static String get supportWhatsApp => get<String>('supportWhatsApp', '') ?? '';

  /// تحميل الافتراضيات المرفقة من assets/remote_config.json
  static Future<void> loadBundled() async {
    final inst = instance;
    if (inst._loadedLocal) return;
    try {
      final raw = await rootBundle.loadString('assets/remote_config.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _mergeInto(inst._values, decoded);
        inst._loadedLocal = true;
      }
    } catch (_) {
      inst._loadedLocal = true;
    }
  }

  /// الجلب من الخادم مع مهلة قصيرة — الفشل صامت والافتراضي يبقى
  static Future<bool> refreshFromServer({Duration timeout = const Duration(seconds: 4)}) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.settingsPublic).timeout(timeout);
      if (res.isNotEmpty) {
        final cfg = (res['config'] as Map<String, dynamic>?) ?? res;
        _mergeInto(instance._values, cfg);
        instance._lastFetchAt = DateTime.now();
        return true;
      }
    } catch (_) {
      // الوضع المحلي — الافتراضيات المرفقة تكفي
    }
    return false;
  }

  static DateTime? get lastFetchAt => instance._lastFetchAt;

  static void _mergeInto(Map<String, dynamic> target, Map<String, dynamic> src) {
    src.forEach((k, v) {
      if (v is Map<String, dynamic> && target[k] is Map<String, dynamic>) {
        _mergeInto(target[k] as Map<String, dynamic>, v);
      } else {
        target[k] = v;
      }
    });
  }

  /// للتصحيح والعرض في صفحة إعدادات النظام
  static Map<String, dynamic> snapshot() => Map<String, dynamic>.unmodifiable(instance._values);
}
