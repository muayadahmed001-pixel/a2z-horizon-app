// ============================================================
// A2Z HORIZON — الهيكل الرئيسي: توجيه البوابات + فحص اشتراط VPN
// (مطابقة 1:1 لـ page.tsx: فحص VPN + تبديل البوابات التلقائي والتفاعلي)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/network/api_client.dart';
import '../core/pay_pin.dart';
import '../core/remote_config.dart';
import '../state/app_state.dart';
import 'admin/admin_portal.dart';
import 'agent/agent_portal.dart';
import 'common/widgets.dart';
import 'customer/customer_portal.dart';
import 'merchant/merchant_portal.dart';
import 'pos/pos_portal.dart';
import 'rider/rider_portal.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  @override
  void initState() {
    super.initState();
    // REQ العميل 30/11: دعوة ضبط رمز الدفع تُعرض من Shell (سياق حي بعد الدخول)
    // — شاشة الدخول تُدمَّر بواسطة AnimatedSwitcher فور نجاح الدخول فكان
    //   استدعاؤها من سياقها الميت يرمي «deactivated widget's ancestor» ولا يفعل شيئاً
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      try {
        await PayPin.maybeOfferSetup(context, context.read<AppState>());
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    if (app.seeding) {
      // ألوان الثيم (فاتح/ليلي) بدل كحلي/ذهبي ثابتين ينفجران في الوضع الفاتح
      final cs = Theme.of(context).colorScheme;
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: cs.primary),
              const SizedBox(height: 16),
              Text(
                'جارٍ تهيئة الخزائن والبيانات المحلية…',
                style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700),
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
    final Widget portal = switch (app.activePortal) {
      'admin' => const AdminPortal(),
      'merchant' => const MerchantPortal(),
      'pos' => const PosPortal(),
      'driver' => const RiderPortal(),
      'agent' => const AgentPortal(), // بوابة وكيل التغذية (REQ العميل)
      _ => const CustomerPortal(),
    };

    // v16.30 (QA): تثبيت موقع البوابة في الشجرة — كانت البوابة تُبنى في موضعين
    // مختلفين (Column مع شريط الأوفلاين مقابل إرجاعها مباشرة) فيُفقد كل حالة
    // داخلها (التبويب والفرع والنماذج) عند أي bump أو تغيّر حالة الخادم.
    // الآن: Column واحد بثلاثة خانات ثابتة، والخانة الثالثة دائماً هي البوابة.
    final banners = _securitySeasonBanners(app);
    final bool offline = !app.serverOnline;
    return Column(
      children: [
        offline
            ? _OfflineBanner(
                onRetry: () {
                  // إعادة المحاولة الحقيقية: تصفير نافذة الأوفلاين قبل التحديث
                  // حتى لا يفشل الطلب فوراً برسالة «تعذر الاتصال» دون محاولة فعلية
                  ApiClient.markServerOnline();
                  context.read<AppState>().bump();
                },
              )
            : const SizedBox.shrink(),
        banners ?? const SizedBox.shrink(),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: offline || banners != null,
            child: portal,
          ),
        ),
      ],
    );
  }
}

/// v16.9: لافتات أعلى البوابة — حارس الجهاز (روت/محاكي/VPN) + البانر الموسمي
/// من التكوين المُدار من الخادم (نمط ون كاش: ramadan_config بلا تحديث متجر)
Widget? _securitySeasonBanners(AppState app) {
  final warnings = <Widget>[];
  final guard = app.guardReport;
  if (guard != null && guard.warnings.isNotEmpty) {
    warnings.add(_ThinBanner(
      color: const Color(0xFFB45309),
      icon: Icons.security_rounded,
      text: guard.warnings.first,
    ));
  }
  if (RemoteConfig.seasonEnabled && RemoteConfig.seasonTitle.isNotEmpty) {
    warnings.add(_ThinBanner(
      color: const Color(0xFF0E7490),
      icon: null,
      emoji: RemoteConfig.seasonIcon,
      text: '${RemoteConfig.seasonTitle} — ${RemoteConfig.seasonMessage}',
    ));
  }
  if (warnings.isEmpty) return null;
  return Column(mainAxisSize: MainAxisSize.min, children: warnings);
}

class _ThinBanner extends StatelessWidget {
  final Color color;
  final IconData? icon;
  final String? emoji;
  final String text;
  const _ThinBanner({required this.color, required this.text, this.icon, this.emoji});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.14),
      child: SafeArea(
        bottom: false,
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              if (icon != null) Icon(icon, size: 16, color: color),
              if (emoji != null) Text(emoji!, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شريط "وضع عدم الاتصال" — يوضح أن البيانات معروضة من الجهاز مع زر إعادة محاولة
class _OfflineBanner extends StatelessWidget {
  final VoidCallback onRetry;
  const _OfflineBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.secondaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            children: [
              Icon(Icons.cloud_off_rounded, size: 18, color: cs.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // v16.28 UI: كان نصاً أطول بسطر واحد يُقص بنقاط على شاشات 360
                      // — اختصرناه وسمحنا بسطرين فلا يُقطع أبداً
                      'وضع عدم الاتصال — بياناتك محفوظة محلياً بأمان',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.onSecondaryContainer),
                    ),
                    // سبب الفشل الفعلي (انقطاع/مهلة/حماية استضافة) — تشخيص فوري بدون أدوات
                    if (ApiClient.lastServerFailureReason?.isNotEmpty ?? false)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          ApiClient.lastServerFailureReason!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, height: 1.25, fontWeight: FontWeight.w600, color: cs.onSecondaryContainer),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إعادة المحاولة',
                style: IconButton.styleFrom(
                  fixedSize: const Size(44, 44),
                  minimumSize: const Size(44, 44),
                  padding: EdgeInsets.zero,
                ),
                icon: Icon(Icons.refresh_rounded, size: 20, color: cs.onSecondaryContainer),
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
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
                        onPressed: () async {
                          final ok = await A2ZDialogs.confirm(
                            context,
                            title: 'تسجيل الخروج؟',
                            message: 'ستُغلق جلستك على هذا الجهاز ويمكنك الدخول مجدداً في أي وقت.',
                            confirmLabel: 'خروج آمن',
                            danger: true,
                          );
                          if (ok && context.mounted) app.logout();
                        },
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
