// ============================================================
// A2Z HORIZON — شاشة الإقلاع (Splash) بهوية A2Z
// تظهر أثناء تهيئة الخزائن والبيانات المحلية (app.seeding)
// أو أثناء أي تحميل أولي للتطبيق — نفس هوية شاشة الدخول.
// ============================================================
import 'package:flutter/material.dart';

import '../core/theme.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.label});

  /// نص الحالة أسفل المؤشر (افتراضياً: جارٍ تجهيز التطبيق…).
  final String? label;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: A2Z.gradC,
      body: Container(
        decoration: const BoxDecoration(gradient: A2Z.royalBlueGradient),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                A2ZSpace.xxl,
                A2ZSpace.xxl,
                A2ZSpace.xxl,
                A2ZSpace.xxl + bottomInset,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // شعار التطبيق الرسمي داخل إطار ذهبي
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(A2ZRadius.xxl),
                      border: Border.all(
                        color: A2Z.gold.withValues(alpha: 0.9),
                        width: 2,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.32),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(A2ZRadius.xxl - 2),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 104,
                        height: 104,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: A2ZSpace.xl),
                  const Text(
                    'A2Z Super App',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      fontFamily: 'A2Z',
                    ),
                  ),
                  const SizedBox(height: A2ZSpace.sm),
                  const Text(
                    'محفظتك الآمنة — من الألف إلى الياء',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFBBDEFB),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: A2ZSpace.xxxl),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: Colors.white.withValues(alpha: 0.92),
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  const SizedBox(height: A2ZSpace.lg),
                  Text(
                    label ?? 'جارٍ تجهيز التطبيق…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
