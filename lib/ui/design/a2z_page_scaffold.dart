// ============================================================
// A2Z Design Language 2.0 — هيكل الصفحة الموحد
// A2ZPageScaffold: خلفية + شريط علوي + جسم + شريط سفلي اختياري.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';

class A2ZPageScaffold extends StatelessWidget {
  const A2ZPageScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomBar,
    this.floatingActionButton,
    this.backgroundColor,
    this.padding,
    this.safeArea = true,
    this.resizeToAvoidBottomInset = true,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomBar;
  final Widget? floatingActionButton;
  final Color? backgroundColor;

  /// حشوة موحدة حول الجسم (مثلاً `A2ZSpace.page`).
  final EdgeInsetsGeometry? padding;
  final bool safeArea;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    Widget content = body;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    if (safeArea) {
      content = SafeArea(top: appBar == null, child: content);
    }
    return Scaffold(
      backgroundColor: backgroundColor ?? A2Z.bgOf(context),
      appBar: appBar,
      body: content,
      bottomNavigationBar: bottomBar,
      floatingActionButton: floatingActionButton,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
    );
  }
}
