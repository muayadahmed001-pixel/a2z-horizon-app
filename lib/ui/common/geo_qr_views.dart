// ============================================================
// A2Z HORIZON — حزمة الخرائط التفاعلية وكود QR والأمان الرقمي
// مطابقة تامة 100% مع Next.js: map-kit.tsx & qr-kit.tsx
// ============================================================
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/emvco_qr.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme.dart';
import 'widgets.dart';

// مركز اليمن الافتراضي (صنعاء)
const double kYemenDefaultLat = 15.3694;
const double kYemenDefaultLng = 44.1910;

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
  final double? storeLat;
  final double? storeLng;
  final double? customerLat;
  final double? customerLng;
  final String? storeName;
  final String? customerAddress;
  final String? orderCode;
  final String? driverLocationAt;
  final VoidCallback? onCallDriver;
  final VoidCallback? onCallStore;

  const A2ZDeliveryMapView({
    super.key,
    this.markers = const [],
    this.driverLat,
    this.driverLng,
    this.storeLat,
    this.storeLng,
    this.customerLat,
    this.customerLng,
    this.storeName,
    this.customerAddress,
    this.orderCode,
    this.driverLocationAt,
    this.onCallDriver,
    this.onCallStore,
  });

  @override
  State<A2ZDeliveryMapView> createState() => _A2ZDeliveryMapViewState();
}

class _A2ZDeliveryMapViewState extends State<A2ZDeliveryMapView>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  double _zoom = 1.0;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  /// إحداثيات الكابتن تُحسب فقط إذا كانت حديثة (GPS خادمي) — وإلا يعرض
  /// التصميم التفاعلي نفسه بموقع الكابتن الافتراضي كما في الإصدار السابق.
  double? get _liveDriverLat => isFreshDriverLocation(
        latitude: widget.driverLat,
        longitude: widget.driverLng,
        updatedAt: widget.driverLocationAt,
      )
      ? widget.driverLat
      : null;

  double? get _liveDriverLng => isFreshDriverLocation(
        latitude: widget.driverLat,
        longitude: widget.driverLng,
        updatedAt: widget.driverLocationAt,
      )
      ? widget.driverLng
      : null;

  double get _calculatedDistanceKm {
    final dLat = _liveDriverLat ?? kYemenDefaultLat;
    final dLng = _liveDriverLng ?? kYemenDefaultLng;
    final cLat = widget.customerLat ?? (dLat + 0.02);
    final cLng = widget.customerLng ?? (dLng + 0.02);
    return geoDistanceKm(dLat, dLng, cLat, cLng);
  }

  int get _calculatedEtaMins {
    final dist = _calculatedDistanceKm;
    return math.max(3, (dist * 3.5).round());
  }

  @override
  Widget build(BuildContext context) {
    final distance = _calculatedDistanceKm;
    final eta = _calculatedEtaMins;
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
                final pinMaxWidth = (mapConstraints.maxWidth / 3 - 12).clamp(
                  72.0,
                  160.0,
                );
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

                    // دائرة نطاق التغطية النبضية
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, _) {
                        return Center(
                          child: Container(
                            width: 140 + (_pulseController.value * 24),
                            height: 140 + (_pulseController.value * 24),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0x141976D2),
                              border: Border.all(
                                color: Color.lerp(
                                  const Color(0x331976D2),
                                  const Color(0x661976D2),
                                  _pulseController.value,
                                )!,
                                width: 1.5,
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                    // مسار التوصيل المتقطع الواصل بين النقاط
                    CustomPaint(
                      size: const Size(double.infinity, 240),
                      painter: _RoutePolylinePainter(),
                    ),

                    // دبابيس المواقع الثلاثة
                    // 1) المتجر (اليمين)
                    Positioned(
                      top: 18,
                      right: 8,
                      child: _buildPin(
                        title: widget.storeName ?? 'المتجر',
                        icon: Icons.storefront,
                        gradient: const [Color(0xFF1E88E5), Color(0xFF0D47A1)],
                        badgeColor: const Color(0xFFD1E4FF),
                        maxLabelWidth: pinMaxWidth,
                      ),
                    ),

                    // 2) السائق (الوسط متحرك)
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, _) {
                        return Positioned(
                          top: 88 + (_pulseController.value * 4),
                          left: driverLeft,
                          child: _buildPin(
                            title: 'الكابتن قيد التوصيل',
                            icon: Icons.delivery_dining,
                            gradient: const [
                              Color(0xFF00B0FF),
                              Color(0xFF00838F),
                            ],
                            badgeColor: const Color(0xFFE0F7FA),
                            isPulse: true,
                            maxLabelWidth: pinMaxWidth,
                          ),
                        );
                      },
                    ),

                    // 3) العميل (اليسار)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: _buildPin(
                        title: widget.customerAddress ?? 'وجهة التسليم',
                        icon: Icons.location_on,
                        gradient: const [Color(0xFFE53935), Color(0xFFB71C1C)],
                        badgeColor: const Color(0xFFFFCDD2),
                        maxLabelWidth: pinMaxWidth,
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
                            tooltip: 'نسخ رابط الموقع إلى خرائط Google',
                            style: IconButton.styleFrom(
                              backgroundColor: colors.surface,
                              foregroundColor: colors.primary,
                            ),
                            onPressed: () {
                              final lat =
                                  widget.customerLat ?? kYemenDefaultLat;
                              final lng =
                                  widget.customerLng ?? kYemenDefaultLng;
                              Clipboard.setData(
                                ClipboardData(text: googleMapsLink(lat, lng)),
                              );
                              toast(
                                context,
                                'تم نسخ رابط الموقع في خرائط Google',
                              );
                            },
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
                        'الوصول المتوقع',
                        style: TextStyle(
                          fontSize: 10,
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '~$eta دقيقة',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: colors.onPrimaryContainer,
                        ),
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
                            'المسافة: ${distance.toStringAsFixed(1)} كم',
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
                          : 'الكابتن في طريقه إليك',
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

class _RoutePolylinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1976D2)
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(size.width - 70, 80)
      ..cubicTo(size.width * 0.55, 90, 160, 120, 65, size.height - 40);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================
// 2) شاشة اختيار وتحديد الموقع على الخريطة (A2ZMapPickerSheet)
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
  late double _lat;
  late double _lng;
  Offset _pinPos = const Offset(180, 180);

  @override
  void initState() {
    super.initState();
    _lat = widget.initialLat ?? kYemenDefaultLat;
    _lng = widget.initialLng ?? kYemenDefaultLng;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // رأس الشاشة
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.edit_location_alt,
                    color: Color(0xFF1976D2),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تحديد موقع التوصيل على الخريطة',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        'انقر أو اسحب الدبوس لتحديد مكانك الدقيق',
                        style: TextStyle(
                          fontSize: 11,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // منطقة الخريطة التفاعلية
          Expanded(
            child: GestureDetector(
              onTapDown: (details) {
                setState(() {
                  _pinPos = details.localPosition;
                  _lat = kYemenDefaultLat + (_pinPos.dy - 180) * 0.0005;
                  _lng = kYemenDefaultLng + (_pinPos.dx - 180) * 0.0005;
                });
              },
              onPanUpdate: (details) {
                setState(() {
                  _pinPos += details.delta;
                  _lat = kYemenDefaultLat + (_pinPos.dy - 180) * 0.0005;
                  _lng = kYemenDefaultLng + (_pinPos.dx - 180) * 0.0005;
                });
              },
              child: Stack(
                children: [
                  CustomPaint(
                    size: Size.infinite,
                    painter: _MapGridPainter(zoom: 1.2),
                  ),

                  // دبوس الموقع المختار
                  Positioned(
                    left: _pinPos.dx - 20,
                    top: _pinPos.dy - 44,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A1F44),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'الموقع المختار',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.location_on,
                          color: Color(0xFFE53935),
                          size: 42,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // شريط الإحداثيات والتأكيد
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'الإحداثيات المختارة:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    Text(
                      '${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: Color(0xFF1976D2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1976D2),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      widget.onConfirm((lat: _lat, lng: _lng));
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'تأكيد وحفظ الموقع المختار',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 3) كود الاستلام الدوار والباركود الآمن (CustomerRollingPinQrSheet)
// ============================================================
// ============================================================
// 3) رمز تأكيد الاستلام الآمن (QR + رمز مرتبط بالطلب)
// ============================================================
class CustomerRollingPinQrSheet extends StatefulWidget {
  final String orderCode;
  final String initialPin;

  const CustomerRollingPinQrSheet({
    super.key,
    required this.orderCode,
    required this.initialPin,
  });

  @override
  State<CustomerRollingPinQrSheet> createState() =>
      _CustomerRollingPinQrSheetState();
}

class _CustomerRollingPinQrSheetState extends State<CustomerRollingPinQrSheet> {
  @override
  Widget build(BuildContext context) {
    final validPin = RegExp(r'^\d{4}$').hasMatch(widget.initialPin);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'رمز وتأكيد الاستلام الآمن',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'إغلاق',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'أعطِ هذا الرمز للكابتن فقط عند استلام طلبك يداً بيد لتحرير ضمان المحفظة',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
          ),
          const SizedBox(height: 18),
          if (validPin) ...[
            // كود QR حقيقي قابل للمسح داخل بطاقتنا
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFD1E4FF), width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A0A1F44),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: SizedBox(
                width: 160,
                height: 160,
                child: QrVisual(
                  text: 'A2Z:${widget.orderCode}:${widget.initialPin}',
                  size: 160,
                ),
              ),
            ),
            const SizedBox(height: 16),
            // مربع الرمز المكوّن من 4 أرقام
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F7FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1976D2), width: 1.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.initialPin,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                      fontSize: 28,
                      letterSpacing: 8,
                      color: Color(0xFF0D47A1),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.copy,
                      size: 20,
                      color: Color(0xFF1976D2),
                    ),
                    tooltip: 'نسخ الرمز',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: widget.initialPin));
                      toast(context, 'تم نسخ رمز الاستلام الآمن');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.verified_user_rounded, size: 16, color: A2Z.okOf(context)),
                const SizedBox(width: 6),
                Text(
                  'رمز ثابت مرتبط بالطلب — صالح حتى تأكيد الاستلام',
                  style: TextStyle(
                    fontSize: 11,
                    color: A2Z.ink3Of(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'رقم الطلب: ${widget.orderCode}',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
            ),
          ] else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: A2Z.badSoftOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'رمز الاستلام غير متاح لهذا الطلب حالياً. حدّث الطلب أو تواصل مع الدعم؛ لا تستخدم رمزاً بديلاً.',
                textAlign: TextAlign.center,
                style: TextStyle(color: A2Z.destructiveOf(context), height: 1.5),
              ),
            ),
          const SizedBox(height: 4),
        ],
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
