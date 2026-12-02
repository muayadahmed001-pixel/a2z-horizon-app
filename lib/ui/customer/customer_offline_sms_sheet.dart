// ============================================================
// A2Z HORIZON — وضع الطوارئ بدون نت (SMS) — v16.9
// آلية كاش ONE بالضبط: كائن طلب SMS موحد {txType, amount, currency,
// recipient, brandId, purposeCode, pass} + مدة صلاحية 15 دقيقة +
// رصيد أساسي إلزامي لتغطية تكلفة الرسالة (نقطة جيب الذكية) —
// يُفتح تطبيق الرسائل مباشرة برسالة جاهزة إلى رقم المنصة.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/rate_limiter.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';

Future<void> showOfflineSmsSheet(BuildContext context) async {
  final typeCtrl = <String, String>{
    'BALANCE': 'استعلام رصيد',
    'TRANSFER': 'تحويل',
    'TOPUP': 'شحن رصيد',
    'PAYBILL': 'سداد فاتورة',
  };
  String txType = 'BALANCE';
  final amountCtrl = TextEditingController();
  final recipientCtrl = TextEditingController();
  String currency = 'YER';

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          decoration: BoxDecoration(
            color: Theme.of(ctx).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.portable_wifi_off_rounded, color: Theme.of(ctx).colorScheme.primary, size: 20),
                    const SizedBox(width: 8),
                    Text('وضع الطوارئ بدون نت (SMS)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx))),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'عند غياب الإنترنت تماماً: أرسل طلبك كرسالة نصية موحدة. تكلفة الرسالة 25 ر.ي تخصم من محفظتك، والطلب صالح 15 دقيقة — نمط كاش ONE',
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx), height: 1.6),
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  segments: typeCtrl.entries
                      .map((e) => ButtonSegment(value: e.key, label: Text(e.value, style: const TextStyle(fontSize: 11))))
                      .toList(),
                  selected: {txType},
                  onSelectionChanged: (s) => setSheet(() => txType = s.first),
                ),
                const SizedBox(height: 12),
                if (txType != 'BALANCE') ...[
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'المبلغ', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: recipientCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'رقم المستلم/المشغل', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                ],
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'YER', label: Text('ر.ي')),
                    ButtonSegment(value: 'SAR', label: Text('ر.س')),
                    ButtonSegment(value: 'USD', label: Text(r'$')),
                  ],
                  selected: {currency},
                  onSelectionChanged: (s) => setSheet(() => currency = s.first),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.sms_rounded, size: 18),
                    label: const Text('جهّز الرسالة وأرسلها', style: TextStyle(fontWeight: FontWeight.w800)),
                    onPressed: () async {
                      final app = context.read<AppState>();
                      // محدد المعدل (نمط ون كاش: مهلة على كل عملية)
                      if (!RateLimiter.allow('sms_offline')) {
                        final remain = RateLimiter.remainingSeconds('sms_offline');
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                          content: Text('انتظر $remain ثانية بين رسالة وأخرى — حماية من الإساءة', style: const TextStyle(fontWeight: FontWeight.w700)),
                          behavior: SnackBarBehavior.floating,
                        ));
                        return;
                      }
                      final amount = int.tryParse(amountCtrl.text) ?? 0;
                      final res = await app.wx.offlineSmsDraft(
                        userId: app.me!.id,
                        txType: txType,
                        amount: amount,
                        currency: currency,
                        recipient: recipientCtrl.text,
                      );
                      if (!res.ok) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                            content: Text(res.message, style: const TextStyle(fontWeight: FontWeight.w700)),
                            backgroundColor: const Color(0xFFB91C1C),
                            behavior: SnackBarBehavior.floating,
                          ));
                        }
                        return;
                      }
                      final smsUri = (res.data['smsUri'] ?? '') as String;
                      final pass = (res.data['pass'] ?? '') as String;
                      // خصم تكلفة الرسالة الأساسية (رصيد أساسي — نقطة جيب الذكية)
                      await app.wx.offlineSmsCharge(userId: app.me!.id, idemKey: 'sms:$pass');
                      final uri = Uri.tryParse(smsUri);
                      if (uri != null) {
                        try {
                          await launchUrl(uri);
                        } catch (_) {}
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('فُتح تطبيق الرسائل — أرسل الرسالة كما هي ولا تغيّر محتواها', style: TextStyle(fontWeight: FontWeight.w700)),
                        behavior: SnackBarBehavior.floating,
                      ));
                    },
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
