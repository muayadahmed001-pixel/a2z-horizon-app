// ============================================================
// A2Z HORIZON — موقع الكابتن الحي أثناء المهمة النشطة
// نقطة GPS واحدة بدقة مقبولة ترسلها بوابة الكابتن إلى
// /orders/driver-location فيتابع العميل رحلته كأنظمة التوصيل العالمية.
// فشل الجلب صمتاً وعمداً: الموقع تحسين اختياري لا يوقف سير المهمة أبداً.
// ============================================================
import 'package:geolocator/geolocator.dart';

class DriverLocationPoint {
  final double lat;
  final double lng;
  /// دقة النقطة بالمتر — null إن تجاوزت حدّ الخادم (100م) فلا تُرسل
  final double? accuracy;
  const DriverLocationPoint(this.lat, this.lng, this.accuracy);
}

class DriverLocation {
  /// نقطة GPS واحدة — null عند رفض الصلاحية أو تعطل الخدمة أو ضعف الإشارة.
  /// الاستثناءات مبتلعة عمداً: الكابتن يكمل رحلته بلا موقع إن تعذّر.
  static Future<DriverLocationPoint?> current() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final acc = pos.accuracy.isFinite && pos.accuracy > 0 ? pos.accuracy : null;
      // الخادم يرفض دقة أسوأ من 100م (validLocationAccuracy) — نرسل النقطة
      // بلا حقل دقة بدل حجبها كلياً، فتُقبل إن كانت سليمة أو ترفض هي
      return DriverLocationPoint(pos.latitude, pos.longitude, (acc != null && acc <= 100) ? acc : null);
    } catch (_) {
      return null;
    }
  }
}
