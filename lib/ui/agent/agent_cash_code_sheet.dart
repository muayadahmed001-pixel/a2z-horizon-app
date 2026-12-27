// ============================================================
// A2Z HORIZON — ورقة «صرف كود نقدي» (الوكيل) — سياسة الخادم v16.46.5
// الخادم موقّع الصرف النقدي (redeem / agent-check / confirm-handoff → 503)
// حتى تكامل آلية التسليم والتسوية المثبتة، والبحث المحلي في قاعدة الجهاز
// لا يرى أكواداً أُنشئت على أجهزة أخرى — لذلك لا عرضَ للإدخال ولا محاولة
// صرف: الورقة تُظهر سياسة الخادم بنصها وتوجه إلى البديل المتاح فقط.
// ============================================================
import 'package:flutter/material.dart';
import '../common/premium.dart';
import '../common/sheets.dart';

Future<void> showAgentCashCodeSheet(BuildContext context) async {
  await A2ZBottomSheet.show<void>(
    context: context,
    title: 'صرف كود استرداد نقدي',
    subtitle: 'حالة المسار على الخادم',
    titleIcon: Icons.key_rounded,
    builder: (_) => const _AgentCashCodePolicy(),
  );
}

class _AgentCashCodePolicy extends StatelessWidget {
  const _AgentCashCodePolicy();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumAlert(
          type: PremiumAlertType.warning,
          title: 'الصرف النقدي غير متاح حالياً',
          // نص سياسة الخادم نفسه (cash-code/[action]/route.ts — 503)
          message: 'الصرف النقدي غير متاح حتى تكامل آلية التسليم والتسوية المثبتة.',
        ),
        const SizedBox(height: 12),
        Text(
          'البديل المتاح اليوم:',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurface),
        ),
        const SizedBox(height: 6),
        _PolicyRow(
          icon: Icons.south_west_rounded,
          text: 'العميل يطلب التغذية عبر الوكيل من تطبيقه (تسليم نقداً بيد اليد) — يصلك الطلب في تبويب «الطلبات» وتعتمده بعد استلام النقد بمرجع سند موثق.',
        ),
        const SizedBox(height: 8),
        _PolicyRow(
          icon: Icons.north_east_rounded,
          text: 'الاسترداد النقدي عبر الوكيل موقوف كذلك — العميل يستخدم استرداد المنصة (بنك/محفظة) من تطبيقه.',
        ),
      ],
    );
  }
}

class _PolicyRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _PolicyRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: cs.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, height: 1.6),
          ),
        ),
      ],
    );
  }
}
