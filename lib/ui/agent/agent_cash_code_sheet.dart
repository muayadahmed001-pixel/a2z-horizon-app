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
import '../common/widgets.dart';

Future<void> showAgentCashCodeSheet(BuildContext context) async {
  final codeCtrl = TextEditingController();
  final app = context.read<AppState>();
  bool busy = false;
  String? error;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierLabel: 'إغلاق',
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ترويسة بإغلاق واضح (كانت الورقة بلا زر إغلاق ولا تسمية حاجز)
              Row(
                children: [
                  Icon(Icons.key_rounded, color: Theme.of(ctx).colorScheme.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text('صرف كود استرداد نقدي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx)))),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'إغلاق',
                    onPressed: busy ? null : () => Navigator.pop(ctx),
                  ),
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
                enabled: !busy,
                textAlign: TextAlign.center,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 10, color: A2Z.inkOf(ctx)),
                decoration: InputDecoration(
                  labelText: 'كود الاسترداد (6 أرقام)',
                  border: const OutlineInputBorder(),
                  counterText: '',
                  errorText: error,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(ctx),
                    foregroundColor: Theme.of(ctx).colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: busy
                      ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Theme.of(ctx).colorScheme.onPrimary))
                      : const Icon(Icons.payments_rounded, size: 18),
                  label: Text(busy ? 'جارٍ التحقق والصرف…' : 'تحقق وصرف', style: const TextStyle(fontWeight: FontWeight.w800)),
                  onPressed: busy
                      ? null
                      : () async {
                          final code = codeCtrl.text.trim();
                          if (code.length != 6) {
                            setSheetState(() => error = 'الكود 6 أرقام — اطلبه من المستلم وأدخله كاملاً');
                            return;
                          }
                          // قفل الازدواج: الضغط المزدوج كان يرسل طلبين قبل الرد
                          setSheetState(() {
                            busy = true;
                            error = null;
                          });
                          final res = await app.wx.cashCodeRedeem(agentId: app.me!.id, code: code);
                          if (!ctx.mounted) return;
                          if (!res.ok) {
                            // الورقة تبقى مفتوحة مع سبب الرفض داخل الحقل (الرسائل الخام من SnackBar
                            // كانت تظهر خلف الورقة)
                            setSheetState(() {
                              busy = false;
                              error = res.message;
                            });
                            HapticFeedback.heavyImpact();
                            app.bump();
                            return;
                          }
                          Navigator.pop(ctx);
                          toast(ctx, res.message);
                          app.bump();
                        },
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('تراجع — إغلاق', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
