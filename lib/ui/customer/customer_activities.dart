// ============================================================
// A2Z HORIZON — شاشة الأنشطة (مطابقة لـ activities-screen.tsx في Next.js)
// بطاقتان رئيسيتان: «انضم بنشاطك التجاري» + «دخول الفريق»
// تدفق الانضمام: فئة كبرى ← نشاط تفصيلي ← بيانات المنشأة ← إرسال للإدارة
// متابعة طلبات الانضمام + طلباتي ودورة حياة التوصيل
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/join_flow_sheet.dart';
import '../common/widgets.dart';
import 'customer_activities_view.dart';

export '../common/join_flow_sheet.dart';

class CustomerActivitiesScreen extends StatelessWidget {
  final VoidCallback? onOpenMarket;
  const CustomerActivitiesScreen({super.key, this.onOpenMarket});

  @override
  Widget build(BuildContext context) {
    return CustomerActivitiesView(onOpenMarket: onOpenMarket);
  }
}

// ============================================================
// تدفق الانضمام التجاري التفاعلي (Next.js Multi-step Join Flow)
// 1) الفئة الكبرى ← 2) النشاط التفصيلي ← 3) بيانات المنشأة ← إرسال
// ============================================================
class JoinFlowModal extends StatelessWidget {
  const JoinFlowModal({super.key});

  @override
  Widget build(BuildContext context) {
    return const JoinFlowSheet();
  }
}

// ============================================================
// قاعدة منطقية موحدة للدخول الموجه حسب الدور (إصلاح منطقي 100%):
// - ورقة «دخول الفريق» توجّه موظفي المنشآت (تاجر / نقطة بيع) فقط.
// - ورقة «دخول مزودي الخدمات» تقبل حسابات التوصيل واللوجستيات فقط.
// أي حساب بلا صلاحية مطابقة يُرفض برسالة واضحة — بلا توجيه خاطئ صامت.
// ============================================================
class _RoleGate {
  _RoleGate._();

  /// نتيجة فحص البوابات بعد نجاح تسجيل الدخول
  static bool routeTo(BuildContext context, AppState app,
      {required List<String> accepted, required String portal,
      required String rejectMsg}) {
    if (accepted.any(app.availablePortals.contains)) {
      if (app.availablePortals.contains(portal)) app.setPortal(portal);
      return true;
    }
    toast(context, rejectMsg, error: true);
    return false;
  }
}

// ============================================================
// بوابة الدخول للفريق — أولاً تختار نوع الفريق (REQ العميل 29/11):
// مربعان: «فريق تابع للنشاط التجاري» (تاجر/نقطة بيع) أو «فريق تابع للمنصة» (توصيل المنصة)
// ثم تفتح ورقة الدخول المطابقة — بلا توجيه خاطئ صامت
// ============================================================
class TeamGateSheet extends StatelessWidget {
  const TeamGateSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const TeamGateSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.groups_rounded, color: cs.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الدخول للفريق', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context))),
                    Text('اختر نوع الفريق المناسب لك', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
              IconButton(tooltip: 'إغلاق', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 24),
          // ===== المربع الأول: فريق تابع للنشاط التجاري + شركة التوصيل =====
          _TeamGateBox(
            icon: Icons.storefront_rounded,
            title: 'دخول فريق تابع للنشاط التجاري',
            sub: 'موظفو المحلات والمطاعم ونقاط البيع وفريق شركة التوصيل — كاشير • مشرف • مالك متجر',
            onTap: () {
              Navigator.pop(context);
              TeamLoginModal.show(context);
            },
          ),
          const SizedBox(height: 12),
          // ===== المربع الثاني: فريق تابع للمنصة =====
          _TeamGateBox(
            icon: Icons.local_shipping_rounded,
            title: 'دخول فريق تابع للمنصة',
            sub: 'كباتن التوصيل وفرق الشحن واللوجستيات المعتمدة من A2Z',
            onTap: () {
              Navigator.pop(context);
              ServiceProvidersLoginModal.show(context);
            },
          ),
          const SizedBox(height: 8),
          Text(
            'إن كنت شركة توصيل كاملة وتريد الانضمام كغرفة — سجّل من بطاقة «سجّل غرفة توصيل» في هذه الشاشة',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, height: 1.5, color: A2Z.ink3Of(context)),
          ),
        ],
      ),
    );
  }
}

class _TeamGateBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  const _TeamGateBox({required this.icon, required this.title, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.primary.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: cs.primary, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                    const SizedBox(height: 3),
                    Text(sub, style: TextStyle(fontSize: 11, height: 1.4, color: A2Z.inkSoftOf(context))),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.primary, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ورقة دخول الفريق (كاشير / كابتن / مشرف)
// ============================================================
class TeamLoginModal extends StatefulWidget {
  const TeamLoginModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const TeamLoginModal(),
    );
  }

  @override
  State<TeamLoginModal> createState() => _TeamLoginModalState();
}

class _TeamLoginModalState extends State<TeamLoginModal> {
  final phoneCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool busy = false;
  bool showPass = false;

  @override
  void dispose() {
    phoneCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: A2Z.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.primary.withValues(alpha: 0.30)),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.badge_rounded, color: cs.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'دخول أعضاء الفريق',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context)),
                    ),
                    Text(
                      'كاشير • كابتن • مشرف متاجر • فريق شركة التوصيل',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
              ),
              IconButton(tooltip: 'إغلاق', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 24),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم هاتف الموظف أو اسم المستخدم',
              prefixIcon: Icon(Icons.badge_outlined, color: cs.primary),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: passCtrl,
            obscureText: !showPass,
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: Icon(Icons.lock_outline, color: cs.primary),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              suffixIcon: IconButton(
                tooltip: showPass ? 'إخفاء كلمة المرور' : 'إظهار كلمة المرور',
                icon: Icon(showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => showPass = !showPass),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final app = context.read<AppState>();
                    final r = await app.login(phoneCtrl.text.trim(), passCtrl.text);
                    if (!mounted) return;
                    setState(() => busy = false);
                    if (r.ok && r.data['needsOtp'] == true) {
                      // استجابة الخادم: الرمز يُطلب من شاشة الدخول — لا توجيه صامت
                      toast(context, r.message, warning: true);
                      return;
                    }
                    if (r.ok) {
                      // بوابة الفريق: موظفو المنشآت (تاجر/نقطة بيع) + فريق شركة
                      // التوصيل — مديرها إلى لوحة الشركة والكابتن إلى بوابة الكابتن
                      String portal = 'merchant';
                      if (app.availablePortals.contains('merchant')) {
                        portal = 'merchant';
                      } else if (app.availablePortals.contains('pos')) {
                        portal = 'pos';
                      } else if (app.availablePortals.contains('delivery')) {
                        // v16.51: مدير شركة توصيل معتمد → لوحة شركة التوصيل
                        portal = 'delivery';
                      } else if (app.availablePortals.contains('driver')) {
                        // v16.51: كابتن لدى شركة توصيل → بوابة الكابتن
                        portal = 'driver';
                      }
                      final routed = _RoleGate.routeTo(
                        context,
                        app,
                        accepted: const ['merchant', 'pos', 'delivery', 'driver'],
                        portal: portal,
                        rejectMsg: 'هذا الحساب لا يملك بوابة عمل (تاجر/نقطة بيع/شركة توصيل) — تحقق من الفريق المناسب لحسابك',
                      );
                      if (routed) {
                        // التخطير قبل الإغلاق — سياق الورقة يبطل بعد pop
                        toast(context, 'تم فتح بوابة العمل — ${app.me?.name}');
                        if (context.mounted) Navigator.pop(context);
                      }
                    } else {
                      toast(context, r.message, error: true);
                    }
                  },
            child: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('تسجيل الدخول لبوابة العمل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ورقة دخول مزودي الخدمات — فريق التوصيل واللوجستيات الخاص بالمنصة
// (REQ العميل 28/11: مربع مستقل بجوار بطاقات الشاشة الثالثة)
// منطق محكم: تُقبل حسابات التوصيل فقط وتوجّه مباشرة إلى بوابة الكابتن
// ============================================================
class ServiceProvidersLoginModal extends StatefulWidget {
  const ServiceProvidersLoginModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const ServiceProvidersLoginModal(),
    );
  }

  @override
  State<ServiceProvidersLoginModal> createState() => _ServiceProvidersLoginModalState();
}

class _ServiceProvidersLoginModalState extends State<ServiceProvidersLoginModal> {
  final phoneCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool busy = false;
  bool showPass = false;

  @override
  void dispose() {
    phoneCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: A2Z.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.primary.withValues(alpha: 0.30)),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.local_shipping_rounded, color: cs.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'دخول مزودي الخدمات',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context)),
                    ),
                    Text(
                      'كباتن التوصيل وفرق الشحن',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
              ),
              IconButton(tooltip: 'إغلاق', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 24),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم هاتف مزود الخدمة',
              prefixIcon: Icon(Icons.local_shipping_outlined, color: cs.primary),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: passCtrl,
            obscureText: !showPass,
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: Icon(Icons.lock_outline, color: cs.primary),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              suffixIcon: IconButton(
                tooltip: showPass ? 'إخفاء كلمة المرور' : 'إظهار كلمة المرور',
                icon: Icon(showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => showPass = !showPass),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final app = context.read<AppState>();
                    final r = await app.login(phoneCtrl.text.trim(), passCtrl.text);
                    if (!mounted) return;
                    setState(() => busy = false);
                    if (r.ok && r.data['needsOtp'] == true) {
                      toast(context, r.message, warning: true);
                      return;
                    }
                    if (r.ok) {
                      // بوابة مزودي الخدمات: حسابات التوصيل واللوجستيات فقط
                      final routed = _RoleGate.routeTo(
                        context,
                        app,
                        accepted: const ['driver'],
                        portal: 'driver',
                        rejectMsg: 'هذا الحساب ليس مزود خدمة — إن كنت موظف متجر استخدم «دخول الفريق»',
                      );
                      if (routed) {
                        toast(context, 'تم فتح بوابة مزودي الخدمات');
                        if (context.mounted) Navigator.pop(context);
                      }
                    } else {
                      toast(context, r.message, error: true);
                    }
                  },
            child: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('تسجيل الدخول لبوابة مزودي الخدمات', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}
