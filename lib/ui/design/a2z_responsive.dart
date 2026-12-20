import 'package:flutter/widgets.dart';

/// Breakpoints shared by dashboard and catalogue grids.
/// Keeps card layouts readable on narrow phones while using available width.
class A2ZResponsive {
  A2ZResponsive._();

  static int gridColumns(
    double width, {
    int compact = 2,
    int medium = 3,
    int expanded = 4,
    double mediumBreakpoint = 600,
    double expandedBreakpoint = 900,
  }) {
    if (width < mediumBreakpoint) return compact;
    if (width < expandedBreakpoint) return medium;
    return expanded;
  }
}
