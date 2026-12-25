import 'package:a2z_horizon/ui/design/a2z_responsive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('A2Z responsive grid breakpoints', () {
    test('uses compact columns below the medium breakpoint', () {
      expect(A2ZResponsive.gridColumns(320), 2);
      expect(A2ZResponsive.gridColumns(599), 2);
    });

    test('uses medium columns between breakpoints', () {
      expect(A2ZResponsive.gridColumns(600), 3);
      expect(A2ZResponsive.gridColumns(899), 3);
    });

    test('uses expanded columns on wide layouts', () {
      expect(A2ZResponsive.gridColumns(900), 4);
      expect(A2ZResponsive.gridColumns(1200), 4);
    });

    test('supports a single-column compact dashboard layout', () {
      expect(
        A2ZResponsive.gridColumns(
          360,
          compact: 1,
          medium: 2,
          expanded: 3,
          mediumBreakpoint: 380,
        ),
        1,
      );
      expect(
        A2ZResponsive.gridColumns(
          400,
          compact: 1,
          medium: 2,
          expanded: 3,
          mediumBreakpoint: 380,
        ),
        2,
      );
    });
  });
}
