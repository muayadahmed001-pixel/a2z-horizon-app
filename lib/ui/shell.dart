// ============================================================
// A2Z HORIZON — الهيكل الرئيسي: توجيه البوابات + فحص اشتراط VPN
// (مطابقة 1:1 لـ page.tsx: فحص VPN + تبديل البوابات التلقائي والتفاعلي)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import 'admin/admin_portal.dart';
import 'customer/customer_portal.dart';
import 'merchant/merchant_portal.dart';
import 'pos/pos_portal.dart';
import 'rider/rider_portal.dart';

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    if (app.seeding) {
      return const Scaffold(
        backgroundColor: A2Z.nightBg,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: A2Z.gold),
              SizedBox(height: 16),
              Text(
                'جارٍ تهيئة الخزائن والبيانات المحلية…',
                style: TextStyle(color: A2Z.goldLight, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      );
    }

    // ===== اشتراط VPN (توجيه العميل: التطبيق يتطلب VPN — مطابقة page.tsx سطر 304) =====
    if (app.vpnRequired && !app.vpnAcknowledged) {
      return const _VpnRequiredScreen();
    }

    // التوجيه إلى البوابة النشطة المختارة
    switch (app.activePortal) {
      case 'admin':
        return const AdminPortal();
      case 'merchant':
        return const MerchantPortal();
      case 'pos':
        return const PosPortal();
      case 'driver':
        return const RiderPortal();
      case 'client':
      default:
        return const CustomerPortal();
    }
  }
}

class _VpnRequiredScreen extends StatelessWidget {
  const _VpnRequiredScreen();

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFE3F2FD), Color(0xFFBBDEFB), Color(0xFF90CAF9)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1976D2).withValues(alpha: 0.35),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.vpn_lock_rounded, size: 48, color: Color(0xFF0D47A1)),
                ),
                const SizedBox(height: 24),
                const Text(
                  'هذا التطبيق يتطلب تفعيل VPN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'سياسة أمان من إدارة المنصة: يعمل التطبيق عبر VPN فقط لحماية بياناتك واجتياز قيود الشبكة.\nفعّل VPN في جهازك ثم أكمل.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.7,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1976D2).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF64B5F6).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.info_outline_rounded, color: Color(0xFF90CAF9), size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'في النسخة النهائية يُفحص الاتصال تلقائياً بالتكامل مع شركات الاتصالات — هذه رسالة تأكيد تجريبية.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF90CAF9)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: () => app.acknowledgeVpn(),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1976D2),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 20),
                        label: const Text(
                          'فعّلت VPN — متابعة',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => app.logout(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('خروج', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
