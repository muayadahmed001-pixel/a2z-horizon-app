// ============================================================
// A2Z HORIZON — مركز التحليل الدفاعي لاستجابات الخادم (v16.3)
// ------------------------------------------------------------
// المشكلة الجذرية: الخادم المنشور قد يكون أقدم من التطبيق (نقاط v16.3
// الجديدة تعيد 404) أو قاعدة الإنتاج بلا الجداول الجديدة (500)، أو
// الاستجابات تأتي بأشكال غير متوقعة (قائمة بدل خريطة، مفتاح مختلف،
// أرقام نصية بدل أرقام) — وكان أي شكل غريب يرمي استثناء خاماً يكسر
// الواجهة أو يعرض رسائل إنجليزية غامضة للمستخدم.
//
// هذا الملف هو الحل المركزي:
//  - ServerResponse: تحليل متسامح للاستجابات (قوائم/خرائط/أنواع).
//  - ServerErrors  : تحويل أي خطأ شبكة/خادم إلى رسالة عربية واضحة.
//  - ServerMeta    : كشف إصدار الخادم وميزاته عبر GET /api/meta
//                    (مرة واحدة لكل جلسة، نتيجة مخزنة).
// لا يعتمد على dart:io (متوافق مع الويب) ولا يعدّل أي تواقيع.
// ============================================================
import 'package:dio/dio.dart';
import 'network/api_client.dart';
import 'network/api_exception.dart';
import 'network/endpoints.dart';

// ============================================================
// ServerResponse — تحليل متسامح لاستجابات الخادم
// ============================================================
class ServerResponse {
  ServerResponse._();

  /// عنصر قائمة جاهز (نسخة `Map<String, dynamic>`) — لتمريره كـ fromJson
  /// عند الجلب إلى قوائم خرائط خام.
  static Map<String, dynamic> mapItem(Map<String, dynamic> m) =>
      Map<String, dynamic>.from(m);

  /// استخراج قائمة من جسم استجابة بأي شكل متوقع:
  ///  1) إن كان الجسم نفسه قائمة → تحليل مباشر.
  ///  2) البحث عن أول مفتاح من [keys] يحوي قائمة (أول قائمة غير فارغة تُرجَع).
  ///  3) دفاعية أخيرة: أول مفتاح آخر في الجسم يحمل قائمة خرائط.
  ///  4) وإلا: قائمة فارغة — لا استثناء إطلاقاً.
  /// العناصر غير الخرائطية أو التالفة تُتخطى بصمت بدل إسقاط القائمة كلها.
  static List<T> list<T>(
    dynamic body, {
    List<String> keys = const ['items', 'list', 'data', 'results'],
    required T Function(Map<String, dynamic>) fromJson,
  }) {
    // 1) الجسم نفسه قائمة
    if (body is List) return _mapList<T>(body, fromJson);
    if (body is! Map) return <T>[];

    // 2) المفاتيح المعروفة بالترتيب — أول قائمة غير فارغة تفوز
    List? firstAnyList;
    for (final k in keys) {
      final v = body[k];
      if (v is List) {
        firstAnyList ??= v;
        final mapped = _mapList<T>(v, fromJson);
        if (mapped.isNotEmpty) return mapped;
      }
    }

    // 3) دفاعية أخيرة: أي مفتاح آخر يحمل قائمة عناصرها خرائط
    for (final entry in body.entries) {
      final v = entry.value;
      if (v is List && !keys.contains(entry.key.toString())) {
        final hasMaps = v.any((e) => e is Map);
        if (hasMaps) {
          firstAnyList ??= v;
          final mapped = _mapList<T>(v, fromJson);
          if (mapped.isNotEmpty) return mapped;
        }
      }
    }

    if (firstAnyList != null) return _mapList<T>(firstAnyList, fromJson);
    return <T>[];
  }

  static List<T> _mapList<T>(
    List raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final out = <T>[];
    for (final e in raw) {
      if (e is Map) {
        try {
          out.add(fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {
          // عنصر تالف — نتخطاه ولا نُسقط القائمة كلها
        }
      }
    }
    return out;
  }

  /// استخراج خريطة من الجسم: إن كان يحوي [key] كخريطة تعيد الداخلية،
  /// وإلا تعيد الجسم نفسه إن كان خريطة، وإلا خريطة فارغة — لا استثناء.
  static Map<String, dynamic> map(dynamic body, {String? key}) {
    if (body is Map) {
      final m = Map<String, dynamic>.from(body);
      if (key != null && m[key] is Map) {
        return Map<String, dynamic>.from(m[key] as Map);
      }
      return m;
    }
    return <String, dynamic>{};
  }

  /// نص متسامح: null → ''، والأرقام والقيم الأخرى → toString مقصوصة
  static String str(dynamic v) {
    if (v == null) return '';
    final s = v.toString().trim();
    return s == 'null' ? '' : s;
  }

  /// رقم متسامح: يقبل int/double والنصوص الرقمية وفواصل الآلاف («1,500»)
  static num? numv(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    if (v is bool) return v ? 1 : 0;
    final s = v.toString().trim().replaceAll(',', '');
    if (s.isEmpty) return null;
    return num.tryParse(s);
  }

  /// منطقي متسامح: true/false/1/0/yes/no/نعم/لا
  static bool? boolv(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = v.toString().trim().toLowerCase();
    if (s == 'true' || s == '1' || s == 'yes' || s == 'y' || s == 'نعم') {
      return true;
    }
    if (s == 'false' || s == '0' || s == 'no' || s == 'n' || s == 'لا') {
      return false;
    }
    return null;
  }
}

// ============================================================
// ServerErrors — رسائل عربية واضحة لكل أنواع الأخطاء
// ============================================================
class ServerErrors {
  ServerErrors._();

  /// ميزة غير موجودة على خادم قديم (404 لنقاط v16.3 الجديدة)
  static const String featureMissing =
      'هذه الميزة تتطلب تحديث خادم المنصة إلى إصدار 16.3+';

  /// الرسالة القياسية لـ 404 على أي نقطة
  static const String notFound404 =
      'الخدمة غير متوفرة على الخادم (404) — الخادم بحاجة إلى التحديث إلى v16.3 من الإدارة';

  static const String _fallback =
      'حدث خطأ غير متوقع أثناء الاتصال بالخادم — أعد المحاولة';

  static bool _hasArabic(String s) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(s);

  /// استخراج رسالة الخادم من جسم الاستجابة (error/message) إن كانت عربية أو مفهومة
  static String? _serverMessage(dynamic data) {
    String? raw;
    if (data is Map) {
      raw = ServerResponse.str(data['error'] ?? data['message']);
    } else if (data is String) {
      final s = data.trim();
      // أجسام HTML/JSON الخام ليست رسائل مناسبة للمستخدم
      raw = (s.isNotEmpty && s.length < 160 && !s.startsWith('<')) ? s : null;
    }
    if (raw == null || raw.isEmpty) return null;
    if (_hasArabic(raw)) return raw;
    // رسائل إنجليزية قصيرة شائعة نترجمها
    final lower = raw.toLowerCase();
    if (lower.contains('unauthorized') || lower.contains('invalid token')) {
      return 'غير مصرح — سجّل الدخول من جديد';
    }
    if (lower.contains('forbidden')) {
      return 'غير مصرح — لا تملك صلاحية هذه العملية';
    }
    if (lower.contains('not found')) return notFound404;
    return null; // لا نعرض إنجليزية خاماً
  }

  /// نص الرسالة حسب كود الاستجابة
  static String _byStatus(int? st, String? serverMsg) {
    switch (st) {
      case 404:
        return notFound404;
      case 401:
        return serverMsg ?? 'غير مصرح (401) — انتهت صلاحية الجلسة، سجّل الدخول من جديد';
      case 403:
        return serverMsg ?? 'غير مصرح (403) — لا تملك صلاحية هذه العملية';
      case 500:
      case 502:
      case 503:
        return 'الخادم مشغول ($st) — حاول لاحقاً';
      case 429:
        return 'طلبات كثيرة جداً خلال فترة قصيرة — انتظر قليلاً ثم أعد المحاولة';
      case 400:
        return serverMsg ?? 'طلب غير صالح — تحقق من البيانات المدخلة';
      default:
        return serverMsg ??
            (st == null ? _fallback : 'حدث خطأ أثناء تنفيذ العملية ($st)');
    }
  }

  /// تحويل أي خطأ (DioException / ApiException / SocketException / غيره)
  /// إلى رسالة عربية واضحة وجاهزة للعرض — لا رسائل إنجليزية خاماً.
  static String message(dynamic err) {
    if (err == null) return _fallback;

    // 1) استثناء العميل الموحد (يحمل كود الاستجابة)
    if (err is ApiException) {
      final st = err.statusCode;
      final raw = err.message.trim();
      final serverMsg = _hasArabic(raw) ? raw : null;
      if (st == null) {
        // فشل اتصال بلا استجابة (مرّ من قاطع الدائرة أو Dio دون كود)
        return 'لا يوجد اتصال بالخادم — تحقق من اتصالك بالإنترنت وحاول مجدداً';
      }
      if (st == 404) return notFound404;
      // رسالة حجب حماية الاستضافة (فحص المتصفح) محددة ومقصودة — تُعرض كما
      // هي ولا تُعمَّم إلى «الخادم مشغول» (تشخيص 04/12 على خادم الإنتاج)
      if (raw.contains('حماية الاستضافة') || raw.contains('فحص المتصفح')) return raw;
      // 5xx: الخادم مشغول — رسالة موحدة مهما كانت رسالة الخادم
      if (st == 500 || st == 502 || st == 503) return 'الخادم مشغول ($st) — حاول لاحقاً';
      // 401/403/غيرها: رسالة الخادم العربية أولاً (مثل «كلمة المرور غير صحيحة») وإلا القياسية
      return serverMsg ?? _byStatus(st, null);
    }

    // 2) خطأ Dio الخام
    if (err is DioException) {
      switch (err.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'انتهت مهلة الاتصال بالخادم — تحقق من سرعة الإنترنت وحاول مجدداً';
        case DioExceptionType.connectionError:
          return 'لا يوجد اتصال بالخادم — تحقق من اتصالك بالإنترنت وحاول مجدداً';
        case DioExceptionType.cancel:
          return 'تم إلغاء الطلب';
        case DioExceptionType.badResponse:
          return _byStatus(
            err.response?.statusCode,
            _serverMessage(err.response?.data),
          );
        default:
          return 'تعذر الوصول إلى الخادم — تحقق من اتصالك بالإنترنت وحاول مجدداً';
      }
    }

    // 3) انقطاع شبكة خام (SocketException…) — بفحص نصي للبقاء متوافقين مع الويب
    final s = err.toString();
    if (s.contains('SocketException') ||
        s.contains('Failed host lookup') ||
        s.contains('Connection refused') ||
        s.contains('Network is unreachable') ||
        s.contains('Connection timed out')) {
      return 'لا يوجد اتصال بالإنترنت — تحقق من شبكتك وحاول مجدداً';
    }

    // 4) استجابة بأشكال غير متوقعة (تحليل/تحويل أنواع)
    if (err is FormatException ||
        s.contains('FormatException') ||
        (s.contains('is not a subtype'))) {
      return 'استجابة غير متوقعة من الخادم — أعد المحاولة أو حدّث الخادم إلى v16.3';
    }

    // 5) أي شيء آخر: نصه إن كان عربياً واضحاً نعرضه، وإلا رسالة عامة
    if (s.isNotEmpty && s.length < 160 && _hasArabic(s)) return s;
    return _fallback;
  }
}

// ============================================================
// ServerMeta — كشف إصدار الخادم وميزاته (GET /api/meta)
// ============================================================
class ServerMeta {
  final String version;
  final List<String> features;
  final Map<String, dynamic> raw;

  const ServerMeta({
    required this.version,
    this.features = const [],
    this.raw = const {},
  });

  bool hasFeature(String name) => features.contains(name);
}

ServerMeta? _serverMetaCache;
bool _serverMetaProbed = false;

/// استقصاء /api/meta مرة واحدة بحد مهلة 4 ثوان.
/// النجاح → تخزين الإصدار والميزات في متغير ثابت.
/// 404 أو أي فشل → null (يُخزن أيضاً حتى لا نعيد إزعاج خادم قديم).
/// [resolve] يحوّل المسار المنطقي ('/api/meta') إلى المسار القابل للطلب.
Future<ServerMeta?> probe({
  required String Function(String path) resolve,
}) async {
  if (_serverMetaProbed) return _serverMetaCache;
  _serverMetaProbed = true;
  try {
    final dio = Dio(
      BaseOptions(
        // الخادم نفسه الذي يتحدث إليه العميل المركزي (لا عنواناً مُشتقاً
        // من المنصة قد يخالفه في الاختبارات أو في بناء بـ --dart-define)
        baseUrl: ApiClient.instance.baseUrl,
        connectTimeout: const Duration(seconds: 4),
        sendTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        responseType: ResponseType.json,
        // 404 = خادم قديم بلا نقطة meta — استجابة لا استثناء
        validateStatus: (code) => code != null && code >= 200 && code < 500,
      ),
    );

    var path = resolve(Endpoints.meta);
    if (!path.startsWith('http://') && !path.startsWith('https://')) {
      // نفس تسوية ApiClient._normalizePath: منع تكرار /api/api
      final base = ApiClient.instance.baseUrl;
      if (base.endsWith('/api') && path.startsWith('/api/')) {
        path = path.substring(4);
      } else if (!path.startsWith('/')) {
        path = '/$path';
      }
    }

    final res = await dio.get<dynamic>(path);
    final code = res.statusCode ?? 0;
    if (code < 200 || code >= 300) return null;

    final body = res.data;
    if (body is! Map) return null;
    var m = Map<String, dynamic>.from(body);
    // دعم الاستجابة المغلفة {ok: true, meta: {...}}
    if (m['meta'] is Map) m = Map<String, dynamic>.from(m['meta'] as Map);

    final version = ServerResponse.str(
      m['version'] ?? m['appVersion'] ?? m['serverVersion'] ?? m['v'],
    );
    if (version.isEmpty) return null;

    final features = <String>[];
    final f = m['features'];
    if (f is List) {
      for (final e in f) {
        final s = e.toString().trim();
        if (s.isNotEmpty && s != 'null') features.add(s);
      }
    }

    _serverMetaCache = ServerMeta(version: version, features: features, raw: m);
    return _serverMetaCache;
  } catch (_) {
    // انقطاع/مهلة/شكل غريب → لا شيء، ولا نعيد المحاولة في هذه الجلسة
    return null;
  }
}

/// آخر نتيجة كشف مخزنة — بدون إعادة طلب شبكي
ServerMeta? getServerMeta() => _serverMetaCache;

/// إعادة تفعيل الكشف (بعد تحديث الخادم مثلاً — الاختياري)
void invalidateServerMeta() {
  _serverMetaProbed = false;
  _serverMetaCache = null;
}
