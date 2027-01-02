// ============================================================
// A2Z HORIZON — الهيكل الرئيسي: توجيه البوابات + فحص اشتراط VPN
// (مطابقة 1:1 لـ page.tsx: فحص VPN + تبديل البوابات التلقائي والتفاعلي)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/network/api_client.dart';
import '../core/pay_pin.dart';
import '../core/remote_config.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import 'admin/admin_portal.dart';
import 'agent/agent_portal.dart';
import 'customer/customer_portal.dart';
import 'provider/provider_portal.dart';
import 'design/a2z_button.dart';
import 'design/a2z_dialog.dart';
import 'design/a2z_network_banner.dart';
import 'merchant/merchant_portal.dart';
import 'network/network_portal.dart';
import 'delivery_company/delivery_company_portal.dart';
import 'pos/pos_portal.dart';
import 'rider/rider_portal.dart';
import 'splash_screen.dart';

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
      // شاشة الإقلاع الموحدة (A2Z Design Language 2.0) — تعمل بالوضعين الفاتح والليلي
      return const SplashScreen(
        key: ValueKey('splash'),
        label: 'جارٍ تهيئة الخزائن والبيانات المحلية…',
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
      'provider' => const ProviderPortal(), // v16.48: بوابة المزود (شبكة/غرفة توصيل)
      // v16.51 (طلب العميل): لوحات إدارة الغرف المعتمدة — شبكة واي فاي وشركة توصيل
      'network' => const NetworkPortal(),
      'delivery' => const DeliveryCompanyPortal(),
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
      color: A2Z.warn, // v16.42: تحذير الهوية بدل كهرمان B45309 الدخيل
      icon: Icons.security_rounded,
      text: guard.warnings.first,
    ));
  }
  if (RemoteConfig.seasonEnabled && RemoteConfig.seasonTitle.isNotEmpty) {
    warnings.add(_ThinBanner(
      color: A2Z.info,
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
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Color c = dark ? Color.lerp(color, Colors.white, 0.45)! : color;
    return Material(
      color: c.withValues(alpha: dark ? 0.18 : 0.14),
      child: SafeArea(
        bottom: false,
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              if (icon != null) Icon(icon, size: 16, color: c),
              if (emoji != null) Text(emoji!, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شريط "وضع عدم الاتصال" (A2ZNetworkBanner) — بياناتك محلية + زر إعادة محاولة.
/// v16.28/16.29 (قرارات سابقة): النص قصير ثابت من سطرين على الأكثر — إلحاق
/// سبب فشل الخادم الخام جعله ٣ أسطر فيضغط المحتوى تحته على شاشات 360/390
/// (شاشة الكابتن: بطاقة المهمة الثانية تخرج من نطاق الرسم كلياً). السبب
/// الفني يظهر في التسجيلات وسجل المزامنة، لا في شريط يُقاس ارتفاعه بالبكسل.
class _OfflineBanner extends StatelessWidget {
  final VoidCallback onRetry;
  const _OfflineBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    const String message = 'وضع عدم الاتصال — بياناتك محفوظة محلياً بأمان';
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: A2ZNetworkBanner(
          status: A2ZNetworkStatus.offline,
          message: message,
          retryLabel: 'إعادة المحاولة',
          onRetry: onRetry,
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
      backgroundColor: A2Z.gradC,
      body: Container(
        decoration: const BoxDecoration(gradient: A2Z.royalBlueGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(A2ZSpace.xxl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(A2ZSpace.xxl),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(A2ZRadius.xxl),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: Container(
                          width: 92,
                          height: 92,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: <Color>[A2Z.royalSoft, Color(0xFFBBDEFB), Color(0xFF90CAF9)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(A2ZRadius.xxl),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.vpn_lock_rounded, size: 48, color: A2Z.onPrimaryContainer),
                        ),
                      ),
                      const SizedBox(height: A2ZSpace.xxl),
                      const Text(
                        'هذا التطبيق يتطلب تفعيل VPN',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: A2ZSpace.md),
                      Text(
                        'سياسة أمان من إدارة المنصة: يعمل التطبيق عبر VPN فقط لحماية بياناتك واجتياز قيود الشبكة.\nفعّل VPN في جهازك ثم أكمل.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.7,
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                      ),
                      const SizedBox(height: A2ZSpace.xxl),
                      A2ZButton(
                        label: 'فعّلت VPN — متابعة',
                        icon: Icons.check_circle_rounded,
                        fullWidth: true,
                        size: A2ZButtonSize.lg,
                        onPressed: () => app.acknowledgeVpn(),
                      ),
                      const SizedBox(height: A2ZSpace.md),
                      A2ZButton(
                        label: 'خروج',
                        variant: A2ZButtonVariant.secondary,
                        icon: Icons.logout_rounded,
                        fullWidth: true,
                        onPressed: () async {
                          final ok = await showA2ZConfirmDialog(
                            context,
                            title: 'تسجيل الخروج؟',
                            message: 'ستُغلق جلستك على هذا الجهاز ويمكنك الدخول مجدداً في أي وقت.',
                            confirmLabel: 'خروج آمن',
                            danger: true,
                            icon: Icons.lock_outline_rounded,
                          );
                          if (ok && context.mounted) app.logout();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
