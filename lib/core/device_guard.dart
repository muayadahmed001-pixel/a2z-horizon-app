// ============================================================
// A2Z HORIZON — حارس الجهاز (كشف الروت/المحاكي/VPN) — v16.9
//
// آلية المحافظ المرجعية (محفظتي safe_device + RootBeer، وجوالي):
// المحفظة المالية يجب ألا تثق بجهاز معدّل بصمت. التنفيذ هنا Dart
// خالص بلا أي حزم أصلية: فحص المسارات الثنائية للروت، خصائص النظام
// عبر getprop، واجهات الشبكة الافتراضية للـ VPN، وبيئة المحاكيات.
// النتيجة: تحذير واضح في الواجهة + تمييز العمليات الحساسة (بدون
// حظر قاسٍ افتراضياً — قرار الحظر يُدار من الإعدادات).
// ============================================================
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;

class DeviceGuardReport {
  final bool likelyRooted;
  final bool likelyEmulator;
  final bool vpnActive;
  final List<String> warnings;
  final bool trusted;

  const DeviceGuardReport({
    required this.likelyRooted,
    required this.likelyEmulator,
    required this.vpnActive,
    required this.warnings,
  }) : trusted = !likelyRooted && !likelyEmulator;
}

class DeviceGuard {
  DeviceGuard._();

  static const List<String> _suPaths = [
    '/system/bin/su',
    '/system/xbin/su',
    '/sbin/su',
    '/system/sd/xbin/su',
    '/data/local/xbin/su',
    '/data/local/bin/su',
    '/system/app/Superuser.apk',
    '/system/etc/init.d/99SuperSUDaemon',
  ];

  static const List<String> _rootApps = [
    '/data/data/com.topjohnwu.magisk',
    '/data/data/eu.chainfire.supersu',
    '/data/data/com.koushikdutta.superuser',
  ];

  static bool _cachedRoot = false;
  static bool _cachedEmulator = false;
  static bool _scanned = false;

  /// فحص شامل — يُستدعى عند الإقلاع ويُخزّن
  static Future<DeviceGuardReport> scan() async {
    if (kIsWeb) {
      return const DeviceGuardReport(likelyRooted: false, likelyEmulator: false, vpnActive: false, warnings: []);
    }
    if (!_scanned) {
      _cachedRoot = await _detectRoot();
      _cachedEmulator = await _detectEmulator();
      _scanned = true;
    }
    final vpn = await isVpnActiveNow();
    final warnings = <String>[
      if (_cachedRoot) 'جهازك يبدو معدّلاً بصلاحيات الروت — محافظك المالية أقل أماناً على الأجهزة المعدّلة',
      if (_cachedEmulator) 'أنت تعمل على محاكي/جهاز افتراضي — بعض عمليات الدفع قد تُقيد',
      if (vpn) 'اتصال VPN نشط — قد تُرفض بعض العمليات الحساسة لحماية حسابك',
    ];
    return DeviceGuardReport(
      likelyRooted: _cachedRoot,
      likelyEmulator: _cachedEmulator,
      vpnActive: vpn,
      warnings: warnings,
    );
  }

  static Future<bool> _detectRoot() async {
    if (kIsWeb) return false;
    try {
      for (final p in _suPaths) {
        final f = File(p);
        if (f.existsSync()) return true;
      }
      for (final p in _rootApps) {
        final d = Directory(p);
        if (d.existsSync()) return true;
      }
      if (Platform.isAndroid) {
        // محاولة تنفيذ su — تفشل على الأجهزة السليمة
        final res = await Process.run('which', ['su']).timeout(const Duration(seconds: 3));
        if (res.exitCode == 0 && (res.stdout as String).trim().isNotEmpty) return true;
        // خصائص النظام عبر getprop
        final props = await Process.run('getprop', ['ro.debuggable']).timeout(const Duration(seconds: 3));
        if ((props.stdout as String).trim() == '1') return true;
        final sec = await Process.run('getprop', ['ro.build.selinux']).timeout(const Duration(seconds: 3));
        if ((sec.stdout as String).trim() == '1') return true;
      }
    } catch (_) {
      // بيئات بلا shell (الويب/سطح المكتب المقيد) — لا قرار روت
    }
    return false;
  }

  static Future<bool> _detectEmulator() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final fp = await Process.run('getprop', ['ro.build.fingerprint']).timeout(const Duration(seconds: 3));
        final s = (fp.stdout as String).toLowerCase();
        const hints = ['generic', 'emulator', 'sdk_gphone', 'nox', 'bluestacks', 'genymotion', 'vbox'];
        for (final h in hints) {
          if (s.contains(h)) return true;
        }
        final br = await Process.run('getprop', ['ro.product.brand']).timeout(const Duration(seconds: 3));
        final b = (br.stdout as String).toLowerCase().trim();
        if (b == 'generic' || b == 'generic_x86' || b == 'android') return true;
      }
      if (Platform.isWindows) {
        return Platform.environment.containsKey('VBOX_SERVICE') == true;
      }
    } catch (_) {}
    return false;
  }

  /// إعادة فحص VPN لحظياً (يتغير مع الشبكة)
  static Future<bool> isVpnActiveNow() async {
    if (kIsWeb) return false;
    try {
      final ifs = await NetworkInterface.list(includeLoopback: false, type: InternetAddressType.any);
      for (final i in ifs) {
        final n = i.name.toLowerCase();
        if (n.startsWith('tun') || n.startsWith('ppp') || n.startsWith('tap')) return true;
      }
    } catch (_) {}
    return false;
  }

  /// اسم مقروء للجهاز — يستخدم في سجل الأجهزة الموثوقة
  static String deviceLabel() {
    if (kIsWeb) return 'متصفح الويب';
    try {
      if (Platform.isAndroid) return 'جهاز أندرويد';
      if (Platform.isIOS) return 'جهاز iOS';
      if (Platform.isWindows) return 'حاسوب ويندوز';
      if (Platform.isMacOS) return 'حاسوب ماك';
      if (Platform.isLinux) return 'حاسوب لينكس';
    } catch (_) {}
    return 'جهاز جديد';
  }

  /// مؤشر تصحيح — لا يعرض أي تحذير في وضع التطوير
  static bool get suppressWarningsInDebug => kDebugMode;
}
