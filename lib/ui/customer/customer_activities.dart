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
// ورقة دخول الفريق (كاشير / كابتن / مشرف)
// ============================================================
class TeamLoginModal extends StatefulWidget {
  const TeamLoginModal({super.key});

  @override
  State<TeamLoginModal> createState() => _TeamLoginModalState();
}

class _TeamLoginModalState extends State<TeamLoginModal> {
  final phoneCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.badge_rounded, color: Color(0xFF2563EB), size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'دخول أعضاء الفريق',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0A1F44)),
                    ),
                    Text(
                      'كاشير نقاط البيع POS • كابتن التوصيل • مشرفي المتاجر',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3),
                    ),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 24),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم هاتف الموظف أو اسم المستخدم',
              prefixIcon: const Icon(Icons.badge_outlined, color: Color(0xFF1976D2)),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: passCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF1976D2)),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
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
                    if (r.ok) {
                      Navigator.pop(context);
                      toast(context, 'مرحباً بعودتك! ${app.me?.name}');
                    } else {
                      toast(context, r.message, error: true);
                    }
                  },
            child: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('تسجيل الدخول لبوابة العمل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ورقة دخول مزودي الخدمات — فريق التوصيل واللوجستيات الخاص بالمنصة
// (REQ العميل 28/11: مربع مستقل بجوار بطاقات الشاشة الثالثة)
// تسجل الدخول وتوجه مباشرة إلى بوابة الكابتن إن توفرت
// ============================================================
class ServiceProvidersLoginModal extends StatefulWidget {
  const ServiceProvidersLoginModal({super.key});

  @override
  State<ServiceProvidersLoginModal> createState() => _ServiceProvidersLoginModalState();
}

class _ServiceProvidersLoginModalState extends State<ServiceProvidersLoginModal> {
  final phoneCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    phoneCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.local_shipping_rounded, color: Color(0xFF059669), size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'دخول مزودي الخدمات',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0A1F44)),
                    ),
                    Text(
                      'فريق التوصيل واللوجستيات الخاص بالمنصة — كباتن التوصيل وفرق الشحن',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3),
                    ),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 24),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم هاتف مزود الخدمة',
              prefixIcon: const Icon(Icons.local_shipping_outlined, color: Color(0xFF059669)),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: passCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF059669)),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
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
                    if (r.ok) {
                      Navigator.pop(context);
                      // التوجيه المباشر لبوابة الكابتن إن توفرت — وإلا تبقى لوحة دوره
                      if (app.availablePortals.contains('driver')) {
                        app.setPortal('driver');
                      }
                      toast(context, 'أهلاً بك في بوابة مزودي الخدمات');
                    } else {
                      toast(context, r.message, error: true);
                    }
                  },
            child: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('تسجيل الدخول لبوابة مزودي الخدمات', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}
