import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/common/geo_qr_views.dart';

void main() {
  group('delivery GPS validation', () {
    test('accepts only a recent valid GPS fix', () {
      final now = DateTime.utc(2026, 12, 21, 10);
      expect(isFreshDriverLocation(
        latitude: 15.3694,
        longitude: 44.1910,
        updatedAt: now.subtract(const Duration(seconds: 50)).toIso8601String(),
        now: now,
      ), isTrue);
    });

    test('rejects missing, invalid, future, and stale locations', () {
      final now = DateTime.utc(2026, 12, 21, 10);
      expect(isFreshDriverLocation(latitude: null, longitude: 44, updatedAt: now.toIso8601String(), now: now), isFalse);
      expect(isFreshDriverLocation(latitude: 100, longitude: 44, updatedAt: now.toIso8601String(), now: now), isFalse);
      expect(isFreshDriverLocation(latitude: 15, longitude: 44, updatedAt: 'not-a-date', now: now), isFalse);
      expect(isFreshDriverLocation(latitude: 15, longitude: 44, updatedAt: now.subtract(const Duration(minutes: 3)).toIso8601String(), now: now), isFalse);
      expect(isFreshDriverLocation(latitude: 15, longitude: 44, updatedAt: now.add(const Duration(seconds: 10)).toIso8601String(), now: now), isFalse);
    });

    test('distance between a point and itself is zero', () {
      expect(geoDistanceKm(15.3694, 44.1910, 15.3694, 44.1910), closeTo(0, 1e-9));
    });
  });

  group('delivery QR binding', () {
    test('extracts PIN only for the expected order', () {
      expect(deliveryPinFromQrPayload(payload: 'A2Z:ORD-123:4567', expectedOrderCode: 'ORD-123'), '4567');
    });

    test('rejects another order, wrong prefix, and malformed PIN', () {
      expect(deliveryPinFromQrPayload(payload: 'A2Z:ORD-999:4567', expectedOrderCode: 'ORD-123'), isNull);
      expect(deliveryPinFromQrPayload(payload: 'OTHER:ORD-123:4567', expectedOrderCode: 'ORD-123'), isNull);
      expect(deliveryPinFromQrPayload(payload: 'A2Z:ORD-123:45A7', expectedOrderCode: 'ORD-123'), isNull);
    });
  });
}
