// ============================================================
// A2Z HORIZON — حزمة الخرائط التفاعلية وكود QR والأمان الرقمي
// مطابقة تامة 100% مع Next.js: map-kit.tsx & qr-kit.tsx
// ============================================================
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/emvco_qr.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme.dart';
import 'widgets.dart';

/// حساب مسافة هافرساين بين نقطتين جغرافيتين بالكيلومترات
double geoDistanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0; // نصف قطر الأرض بالكيلومترات
  final dLat = (lat2 - lat1) * math.pi / 180.0;
  final dLng = (lng2 - lng1) * math.pi / 180.0;
  final la1 = lat1 * math.pi / 180.0;
  final la2 = lat2 * math.pi / 180.0;

  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(la1) * math.cos(la2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// يرفض مواقع الكابتن القديمة أو الإحداثيات غير الصالحة قبل عرضها للعميل.
bool isFreshDriverLocation({
  required double? latitude,
  required double? longitude,
  required String? updatedAt,
  DateTime? now,
  Duration maxAge = const Duration(minutes: 2),
}) {
  if (latitude == null || longitude == null || updatedAt == null) return false;
  if (!latitude.isFinite || !longitude.isFinite || latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) return false;
  final parsed = DateTime.tryParse(updatedAt);
  if (parsed == null) return false;
  final age = (now ?? DateTime.now()).toUtc().difference(parsed.toUtc());
  return !age.isNegative && age <= maxAge;
}

/// يستخرج PIN فقط من QR يطابق رقم الطلب المتوقع؛ يمنع استخدام QR لطلب آخر.
String? deliveryPinFromQrPayload({required String payload, required String expectedOrderCode}) {
  final parts = payload.trim().split(':');
  if (parts.length != 3 || parts[0] != 'A2Z' || parts[1] != expectedOrderCode) return null;
  return RegExp(r'^\d{4}$').hasMatch(parts[2]) ? parts[2] : null;
}

/// رابط فتح الموقع في خرائط Google
String googleMapsLink(double lat, double lng) {
  return 'https://www.google.com/maps?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
}

enum MapPinKind { store, client, drop, driver }

class MapMarkerSpec {
  final double lat;
  final double lng;
  final String label;
  final MapPinKind kind;

  const MapMarkerSpec({
    required this.lat,
    required this.lng,
    required this.label,
    this.kind = MapPinKind.store,
  });
}

// ============================================================
// 1) عرض مواقع التوصيل المسجلة (لا يدّعي تتبع GPS غير متوفر)
// ============================================================
class A2ZDeliveryMapView extends StatefulWidget {
  final List<MapMarkerSpec> markers;
  final double? driverLat;
  final double? driverLng;
  final String? driverLocationAt;
  final double? storeLat;
  final double? storeLng;
  final double? customerLat;
  final double? customerLng;
  final String? storeName;
  final String? customerAddress;
  final String? orderCode;
  final VoidCallback? onCallDriver;
  final VoidCallback? onCallStore;

  const A2ZDeliveryMapView({
    super.key,
    this.markers = const [],
    this.driverLat,
    this.driverLng,
    this.driverLocationAt,
    this.storeLat,
    this.storeLng,
    this.customerLat,
    this.customerLng,
    this.storeName,
    this.customerAddress,
    this.orderCode,
    this.onCallDriver,
    this.onCallStore,
  });

  @override
  State<A2ZDeliveryMapView> createState() => _A2ZDeliveryMapViewState();
}

class _A2ZDeliveryMapViewState extends State<A2ZDeliveryMapView> {
  double _zoom = 1.0;

  bool get _hasDriverPosition => isFreshDriverLocation(
        latitude: widget.driverLat,
        longitude: widget.driverLng,
        updatedAt: widget.driverLocationAt,
      );
  bool get _hasCustomerPosition => widget.customerLat != null && widget.customerLng != null;
  bool get _hasStorePosition => widget.storeLat != null && widget.storeLng != null;
  double? get _calculatedDistanceKm => _hasDriverPosition && _hasCustomerPosition
      ? geoDistanceKm(widget.driverLat!, widget.driverLng!, widget.customerLat!, widget.customerLng!)
      : null;

  (double, double)? get _destinationCoordinates {
    if (_hasCustomerPosition) return (widget.customerLat!, widget.customerLng!);
    if (_hasStorePosition) return (widget.storeLat!, widget.storeLng!);
    return null;
  }

  Future<void> _openDestinationInMaps() async {
    final point = _destinationCoordinates;
    if (point == null) return;
    final uri = Uri.parse(googleMapsLink(point.$1, point.$2));
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) toast(context, 'تعذر فتح تطبيق الخرائط على هذا الجهاز');
  }

  @override
  Widget build(BuildContext context) {
    final distance = _calculatedDistanceKm;
    final colors = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0A1F44),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // لوحة الخريطة الرسومية التفاعلية
          SizedBox(
            height: 240,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, mapConstraints) {
                final pinMaxWidth = (mapConstraints.maxWidth / 3 - 12).clamp(72.0, 160.0);
                final driverLeft = (mapConstraints.maxWidth - pinMaxWidth) / 2;
                return Stack(
                  children: [
                    // خلفية شبكة الخريطة المتجهة
                    CustomPaint(
                      size: const Size(double.infinity, 240),
                      painter: _MapGridPainter(
                        zoom: _zoom,
                        backgroundColor: colors.surfaceContainerHighest,
                        lineColor: colors.outlineVariant.withValues(
                          alpha: 0.55,
                        ),
                        roadColor: colors.surface,
                        roadBorderColor: colors.outlineVariant,
                      ),
                    ),
                    // توضيح صريح: هذه لوحة مواقع تخطيطية وليست خرائط/مسارات ملاحية.
                    Positioned(
                      top: 8,
                      left: 66,
                      right: 66,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Text(
                            'مخطط توضيحي — افتح خرائط Google للملاحة الفعلية',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: colors.onSurfaceVariant),
                          ),
                        ),
                      ),
                    ),

                    // نقاط المواقع لا تظهر إلا عند وجود إحداثيات فعلية.
                    if (_hasStorePosition)
                      Positioned(
                        top: 18,
                        right: 8,
                        child: _buildPin(
                          title: widget.storeName ?? 'المتجر المسجل',
                          icon: Icons.storefront,
                          gradient: const [Color(0xFF1E88E5), Color(0xFF0D47A1)],
                          badgeColor: const Color(0xFFD1E4FF),
                          maxLabelWidth: pinMaxWidth,
                        ),
                      ),
                    if (_hasDriverPosition)
                      Positioned(
                        top: 88,
                        left: driverLeft,
                        child: _buildPin(
                          title: 'آخر موقع GPS حديث للكابتن',
                          icon: Icons.delivery_dining,
                          gradient: const [Color(0xFF00B0FF), Color(0xFF00838F)],
                          badgeColor: const Color(0xFFE0F7FA),
                          maxLabelWidth: pinMaxWidth,
                        ),
                      ),
                    if (_hasCustomerPosition)
                      Positioned(
                        bottom: 8,
                        left: 8,
                        child: _buildPin(
                          title: widget.customerAddress ?? 'وجهة التسليم المسجلة',
                          icon: Icons.location_on,
                          gradient: const [Color(0xFFE53935), Color(0xFFB71C1C)],
                          badgeColor: const Color(0xFFFFCDD2),
                          maxLabelWidth: pinMaxWidth,
                        ),
                      ),
                    if (!_hasStorePosition && !_hasCustomerPosition && !_hasDriverPosition)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          margin: const EdgeInsets.symmetric(horizontal: 74),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.location_searching, size: 28, color: colors.onSurfaceVariant),
                              const SizedBox(height: 8),
                              Text('لم تُسجّل إحداثيات GPS لهذا الطلب', textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.onSurface)),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      right: 10,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: colors.surface.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(8)),
                        child: Text(_hasDriverPosition ? 'موقع الكابتن المرسل عبر GPS' : 'لا يوجد موقع GPS حديث للكابتن',
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: colors.onSurfaceVariant)),
                      ),
                    ),

                    // أزرار التحكم بالتقريب (Zoom + Open Maps)
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Column(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x1F000000),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                IconButton(
                                  tooltip: 'تكبير الخريطة',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 48,
                                    height: 48,
                                  ),
                                  onPressed: () => setState(
                                    () => _zoom = math.min(1.8, _zoom + 0.2),
                                  ),
                                  icon: Icon(
                                    Icons.add,
                                    size: 18,
                                    color: colors.onSurface,
                                  ),
                                ),
                                const Divider(height: 1),
                                IconButton(
                                  tooltip: 'تصغير الخريطة',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 48,
                                    height: 48,
                                  ),
                                  onPressed: () => setState(
                                    () => _zoom = math.max(0.6, _zoom - 0.2),
                                  ),
                                  icon: Icon(
                                    Icons.remove,
                                    size: 18,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          IconButton.filledTonal(
                            tooltip: 'فتح الوجهة المسجلة في خرائط Google',
                            style: IconButton.styleFrom(
                              backgroundColor: colors.surface,
                              foregroundColor: colors.primary,
                            ),
                            onPressed: _destinationCoordinates == null ? null : _openDestinationInMaps,
                            icon: const Icon(Icons.map_outlined, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // لوحة معلومات الشحنة والوقت المتوقع
          Container(
            key: const ValueKey('delivery-map-info-panel'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: colors.surface,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final etaCard = Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'وقت الوصول',
                        style: TextStyle(fontSize: 10, color: colors.onPrimaryContainer, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'غير متاح',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: colors.onPrimaryContainer),
                      ),
                    ],
                  ),
                );
                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.route,
                          size: 14,
                          color: Color(0xFF1976D2),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            distance == null
                                ? 'المسافة: تنتظر موقع GPS للكابتن'
                                : 'المسافة الخطية: ${distance.toStringAsFixed(1)} كم',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.orderCode != null
                          ? 'طلب رقم: ${widget.orderCode}'
                          : (_hasDriverPosition && _hasCustomerPosition
                              ? 'المسافة محسوبة بين إحداثيين مرسلين'
                              : 'لا يوجد تتبع حي لموقع الكابتن بعد'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                );
                final actions = <Widget>[
                  if (widget.onCallDriver != null)
                    IconButton.filledTonal(
                      onPressed: widget.onCallDriver,
                      icon: const Icon(
                        Icons.phone_in_talk,
                        size: 18,
                        color: Color(0xFF1976D2),
                      ),
                      tooltip: 'اتصال بالكابتن',
                    ),
                  if (widget.onCallStore != null)
                    IconButton.filledTonal(
                      onPressed: widget.onCallStore,
                      icon: const Icon(
                        Icons.store,
                        size: 18,
                        color: Color(0xFF0D47A1),
                      ),
                      tooltip: 'اتصال بالمتجر',
                    ),
                ];

                if (constraints.maxWidth < 420) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          etaCard,
                          const SizedBox(width: 12),
                          Expanded(child: details),
                        ],
                      ),
                      if (actions.isNotEmpty)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: actions,
                          ),
                        ),
                    ],
                  );
                }
                return Row(
                  children: [
                    etaCard,
                    const SizedBox(width: 12),
                    Expanded(child: details),
                    ...actions,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPin({
    required String title,
    required IconData icon,
    required List<Color> gradient,
    required Color badgeColor,
    required double maxLabelWidth,
    bool isPulse = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxLabelWidth),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: gradient),
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: gradient.last.withValues(alpha: 0.4),
                blurRadius: isPulse ? 10 : 6,
                spreadRadius: isPulse ? 2 : 0,
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ],
    );
  }
}

class _MapGridPainter extends CustomPainter {
  final double zoom;
  final Color backgroundColor;
  final Color lineColor;
  final Color roadColor;
  final Color roadBorderColor;

  _MapGridPainter({
    required this.zoom,
    this.backgroundColor = const Color(0xFFE2E8F0),
    this.lineColor = const Color(0xFFCBD5E1),
    this.roadColor = Colors.white,
    this.roadBorderColor = const Color(0xFF94A3B8),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = backgroundColor;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    final roadPaint = Paint()
      ..color = roadColor
      ..strokeWidth = 6.0;

    final roadBorderPaint = Paint()
      ..color = roadBorderColor
      ..strokeWidth = 8.0;

    final step = 40.0 * zoom;

    // خطوط الشبكة
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    // مسارات شوارع تخطيطية — لا تمثل شبكة طرق فعلية
    final path1 = Path()
      ..moveTo(0, size.height * 0.4)
      ..cubicTo(
        size.width * 0.3,
        size.height * 0.45,
        size.width * 0.6,
        size.height * 0.25,
        size.width,
        size.height * 0.3,
      );
    canvas.drawPath(path1, roadBorderPaint);
    canvas.drawPath(path1, roadPaint);

    final path2 = Path()
      ..moveTo(size.width * 0.4, 0)
      ..cubicTo(
        size.width * 0.45,
        size.height * 0.4,
        size.width * 0.35,
        size.height * 0.7,
        size.width * 0.6,
        size.height,
      );
    canvas.drawPath(path2, roadBorderPaint);
    canvas.drawPath(path2, roadPaint);
  }

  @override
  bool shouldRepaint(covariant _MapGridPainter oldDelegate) =>
      oldDelegate.zoom != zoom ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.roadColor != roadColor ||
      oldDelegate.roadBorderColor != roadBorderColor;
}


// ============================================================
// 2) اختيار عنوان موثّق عبر GPS أو إحداثيات يدوية
// ============================================================
class A2ZMapPickerSheet extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final ValueChanged<({double lat, double lng})> onConfirm;

  const A2ZMapPickerSheet({
    super.key,
    this.initialLat,
    this.initialLng,
    required this.onConfirm,
  });

  @override
  State<A2ZMapPickerSheet> createState() => _A2ZMapPickerSheetState();
}

class _A2ZMapPickerSheetState extends State<A2ZMapPickerSheet> {
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  bool _locating = false;
  String? _locationError;

  double? get _latitude => double.tryParse(_latController.text.trim());
  double? get _longitude => double.tryParse(_lngController.text.trim());

  bool get _coordinatesValid {
    final lat = _latitude;
    final lng = _longitude;
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  @override
  void initState() {
    super.initState();
    _latController = TextEditingController(
      text: widget.initialLat?.toStringAsFixed(6) ?? '',
    );
    _lngController = TextEditingController(
      text: widget.initialLng?.toStringAsFixed(6) ?? '',
    );
  }

  @override
  void dispose() {
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  Future<void> _captureCurrentLocation() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw const _LocationPickerException('فعّل خدمة الموقع GPS في جهازك ثم أعد المحاولة.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw const _LocationPickerException('لم يتم منح إذن الوصول إلى الموقع.');
      }
      if (permission == LocationPermission.deniedForever) {
        throw const _LocationPickerException(
          'إذن الموقع مرفوض نهائياً. افتح إعدادات التطبيق واسمح بالوصول إلى الموقع أثناء الاستخدام.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!position.latitude.isFinite ||
          !position.longitude.isFinite ||
          position.latitude < -90 ||
          position.latitude > 90 ||
          position.longitude < -180 ||
          position.longitude > 180) {
        throw const _LocationPickerException('أعاد الجهاز إحداثيات غير صالحة.');
      }

      if (!mounted) return;
      setState(() {
        _latController.text = position.latitude.toStringAsFixed(6);
        _lngController.text = position.longitude.toStringAsFixed(6);
      });
    } on _LocationPickerException catch (e) {
      if (mounted) setState(() => _locationError = e.message);
    } on TimeoutException {
      if (mounted) {
        setState(() => _locationError = 'انتهت مهلة تحديد الموقع. تحرّك إلى مكان مفتوح وحاول مجدداً.');
      }
    } on PermissionDeniedException {
      if (mounted) setState(() => _locationError = 'إذن الموقع غير متاح. راجع إعدادات التطبيق.');
    } catch (_) {
      if (mounted) {
        setState(() => _locationError = 'تعذر تحديد موقعك حالياً. تحقق من GPS والإنترنت ثم أعد المحاولة.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _confirm() {
    if (!_coordinatesValid) {
      setState(() => _locationError = 'أدخل خط العرض والطول بأرقام صحيحة ضمن النطاق الجغرافي.');
      return;
    }
    widget.onConfirm((lat: _latitude!, lng: _longitude!));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outlineVariant,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, color: colors.primary, size: 28),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'تحديد موقعك للتوصيل',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'استخدم GPS للحصول على إحداثيات جهازك الفعلية. لا يتم تخمين موقعك من مدينة افتراضية.',
                  style: TextStyle(color: colors.onSurfaceVariant, height: 1.5),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _locating ? null : _captureCurrentLocation,
                  icon: _locating
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location),
                  label: Text(_locating ? 'جارٍ تحديد الموقع...' : 'استخدم موقعي الحالي GPS'),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
                const SizedBox(height: 18),
                Text('أو أدخل الإحداثيات يدوياً', style: TextStyle(fontWeight: FontWeight.w800, color: colors.onSurface)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _latController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        onChanged: (_) => setState(() => _locationError = null),
                        decoration: const InputDecoration(labelText: 'خط العرض Latitude', hintText: '15.369400', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _lngController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        onChanged: (_) => setState(() => _locationError = null),
                        decoration: const InputDecoration(labelText: 'خط الطول Longitude', hintText: '44.191000', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                if (_locationError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_locationError!, style: TextStyle(color: colors.onErrorContainer, height: 1.4)),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _coordinatesValid ? _confirm : null,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('تأكيد وحفظ هذا الموقع'),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
                const SizedBox(height: 8),
                Text(
                  'تأكد من صحة الموقع قبل إرسال الطلب؛ قد يؤثر الموقع الخاطئ على إمكانية التوصيل.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LocationPickerException implements Exception {
  final String message;
  const _LocationPickerException(this.message);
}

// ============================================================
// 3) رمز استلام مرتبط بالخادم (ثابت طوال دورة الطلب)
// ============================================================
class CustomerRollingPinQrSheet extends StatelessWidget {
  final String orderCode;
  final String initialPin;

  const CustomerRollingPinQrSheet({
    super.key,
    required this.orderCode,
    required this.initialPin,
  });

  @override
  Widget build(BuildContext context) {
    final validPin = RegExp(r'^\d{4}$').hasMatch(initialPin);
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('رمز تأكيد الاستلام', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ),
                IconButton(tooltip: 'إغلاق', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'اعرض الرمز للكابتن عند استلام الطلب فعلياً. هذا الرمز مرتبط بالطلب والتحقق منه يتم على الخادم.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 18),
            if (validPin) ...[
              QrVisual(text: 'A2Z:$orderCode:$initialPin', size: 184),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.primary.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      initialPin,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 28, letterSpacing: 8, color: colors.onPrimaryContainer),
                    ),
                    IconButton(
                      icon: Icon(Icons.copy, size: 20, color: colors.primary),
                      tooltip: 'نسخ الرمز',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: initialPin));
                        toast(context, 'تم نسخ رمز الاستلام');
                      },
                    ),
                  ],
                ),
              ),
            ] else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: colors.errorContainer, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  'رمز الاستلام غير متاح لهذا الطلب حالياً. حدّث الطلب أو تواصل مع الدعم؛ لا تستخدم رمزاً بديلاً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onErrorContainer, height: 1.5),
                ),
              ),
            const SizedBox(height: 12),
            Text('رقم الطلب: $orderCode', style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 4) ماسح الكاميرا الذكي للـ QR والباركود (A2ZQrScannerSheet)
// ============================================================
class A2ZQrScannerSheet extends StatefulWidget {
  final String title;
  final ValueChanged<String> onScanned;

  const A2ZQrScannerSheet({
    super.key,
    this.title = 'امسح كود QR أو الباركود',
    required this.onScanned,
  });

  @override
  State<A2ZQrScannerSheet> createState() => _A2ZQrScannerSheetState();
}

class _A2ZQrScannerSheetState extends State<A2ZQrScannerSheet>
    with SingleTickerProviderStateMixin {
  late AnimationController _laserAnim;
  late MobileScannerController _scannerController;
  bool _flashOn = false;
  bool _scanHandled = false;
  final TextEditingController _manualCtrl = TextEditingController();

  /// v16.9: فك حمولة EMVCo MPM (نمط جيب وكاش ONE) — كود التاجر داخل الرمز
  /// يعيد كود المتجر المتوافق مع المسارات القائمة أو النص الخام إن لم يكن EMVCo
  void _submitManual() {
    final val = _manualCtrl.text.trim();
    if (val.isEmpty) return;
    _completeScan(val);
  }

  void _handleCapture(BarcodeCapture capture) {
    if (_scanHandled) return;
    final value = capture.barcodes
        .map((barcode) => barcode.rawValue ?? '')
        .firstWhere((raw) => raw.trim().isNotEmpty, orElse: () => '');
    if (value.trim().isNotEmpty) _completeScan(value.trim());
  }

  void _completeScan(String val) {
    if (_scanHandled || val.trim().isEmpty) return;
    _scanHandled = true;
    String result = val.trim();
    final tags = EmvcoQr.parse(val);
    if (tags != null) {
      final info = EmvcoQr.merchantInfo(tags);
      final acc = info.account ?? '';
      if (acc.toUpperCase().contains('STORE-')) {
        result = 'A2Z-$acc';
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تاجر: ${info.name ?? '—'} ${info.city != null ? '• ${info.city}' : ''} ${info.amount != null ? '• المبلغ ${info.amount}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            backgroundColor: const Color(0xFF15803D),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
    widget.onScanned(result);
    Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    _laserAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
  }

  @override
  void dispose() {
    _laserAnim.dispose();
    _scannerController.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07070B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07070B),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _flashOn ? Icons.flash_on : Icons.flash_off,
              color: _flashOn ? A2Z.gold : Colors.white70, // v16.42: ذهب الهوية بدل amber
            ),
            onPressed: () async {
              try {
                await _scannerController.toggleTorch();
                if (mounted) setState(() => _flashOn = !_flashOn);
              } catch (_) {
                if (mounted) toast(context, 'الفلاش غير متاح على هذا الجهاز', error: true);
              }
            },
            tooltip: 'تشغيل الفلاش',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0x336090D0),
                    width: 1.5,
                  ),
                  color: const Color(0x1A000000),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: MobileScanner(
                        controller: _scannerController,
                        onDetect: _handleCapture,
                        errorBuilder: (context, error) => Container(
                          color: const Color(0xFF111827),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            'تعذر تشغيل الكاميرا: ${error.errorCode.name}\nاستخدم الإدخال اليدوي أدناه.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                    // زوايا التصويب الذهبية الأربعة على معاينة الكاميرا.
                    const Positioned(
                      top: 0,
                      left: 0,
                      child: _CornerBracket(isTop: true, isLeft: true),
                    ),
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: _CornerBracket(isTop: true, isLeft: false),
                    ),
                    const Positioned(
                      bottom: 0,
                      left: 0,
                      child: _CornerBracket(isTop: false, isLeft: true),
                    ),
                    const Positioned(
                      bottom: 0,
                      right: 0,
                      child: _CornerBracket(isTop: false, isLeft: false),
                    ),

                    // خط الليزر العمودي المتحرك
                    AnimatedBuilder(
                      animation: _laserAnim,
                      builder: (context, _) {
                        return Positioned(
                          top: 20 + (_laserAnim.value * 220),
                          left: 10,
                          right: 10,
                          child: Container(
                            height: 2.5,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  A2Z.gold,
                                  Colors.transparent,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: A2Z.gold,
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    const Positioned(
                      bottom: 14,
                      left: 0,
                      right: 0,
                      child: Text(
                        'وجّه الكاميرا نحو الرمز...',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: A2Z.goldLight, // v16.42: ذهب الهوية الفاتح
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // إدخال يدوي كبديل
          Container(
            padding: const EdgeInsets.all(20),
            color: const Color(0xFF0F172A),
            child: Column(
              children: [
                TextField(
                  controller: _manualCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  onSubmitted: (_) => _submitManual(),
                  decoration: InputDecoration(
                    hintText: 'أو أدخل الكود يدوياً هنا...',
                    hintStyle: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF1E293B),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    suffixIcon: IconButton(
                      icon: const Icon(
                        Icons.arrow_forward,
                        color: Color(0xFF60A5FA),
                      ),
                      onPressed: () => _submitManual(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'يدعم قراءة باركود المتجر • كود الطاولة • رمز الاستلام • كود المحفظة • رمز EMVCo للتاجر',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerBracket extends StatelessWidget {
  final bool isTop;
  final bool isLeft;

  const _CornerBracket({required this.isTop, required this.isLeft});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        border: Border(
          top: isTop
              ? const BorderSide(color: A2Z.gold, width: 3.5)
              : BorderSide.none,
          bottom: !isTop
              ? const BorderSide(color: A2Z.gold, width: 3.5)
              : BorderSide.none,
          left: isLeft
              ? const BorderSide(color: A2Z.gold, width: 3.5)
              : BorderSide.none,
          right: !isLeft
              ? const BorderSide(color: A2Z.gold, width: 3.5)
              : BorderSide.none,
        ),
      ),
    );
  }
}
