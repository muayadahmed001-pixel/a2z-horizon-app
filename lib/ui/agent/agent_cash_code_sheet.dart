// ============================================================
// A2Z HORIZON — صرف كود الاسترداد النقدي (الوكيل) — v16.9
// نمط كاش ONE وجوالي: الوكيل يُدخل الكود المؤقت للمستلم، يتحقق
// النظام من الصلاحية ويقيد التدفق فوراً، ثم يسلّم الوكيل النقد.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';

Future<void> showAgentCashCodeSheet(BuildContext context) async {
  final codeCtrl = TextEditingController();
  final app = context.read<AppState>();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.key_rounded, color: Theme.of(ctx).colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Text('صرف كود استرداد نقدي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx))),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'اطلب من المستلم الكود المؤقت وتأكد من هويته، ثم أدخل الكود هنا — المبلغ مجمّد في المنصة ولن يصرف إلا مرة واحدة وصلاحيته 6 ساعات.',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx), height: 1.6),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: codeCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'كود الاسترداد (6 أرقام)', border: OutlineInputBorder(), counterText: ''),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.payments_rounded, size: 18),
                label: const Text('تحقق وصرف', style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () async {
                  if (codeCtrl.text.trim().length != 6) {
                    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                      content: Text('الكود 6 أرقام — اطلبه من المستلم وأدخله كاملاً', style: TextStyle(fontWeight: FontWeight.w700)),
                      behavior: SnackBarBehavior.floating,
                    ));
                    return;
                  }
                  final res = await app.wx.cashCodeRedeem(agentId: app.me!.id, code: codeCtrl.text.trim());
                  if (!ctx.mounted) return;
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                    content: Text(res.message, style: const TextStyle(fontWeight: FontWeight.w700)),
                    backgroundColor: res.ok ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                    behavior: SnackBarBehavior.floating,
                  ));
                  if (res.ok) Navigator.pop(ctx);
                  app.bump();
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
