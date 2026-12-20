// ============================================================
// A2Z HORIZON — مركز تغذية الحساب (REQ العميل 30/11)
// ورقة واحدة: «اختر القناة» (وكيل / بنك / محفظة إلكترونية) + رابطان
// («من جيب آخر لديك» و«مطالباتي السابقة») — أول ما تختار القناة تظهر
// لك قوائم الوكلاء أو حسابات المنصة الخاصة بالقناة.
//
// ويضمّ الملف المكوّنات والأدوات المشتركة لمركز «المزيد» (العمليات المالية):
//   HubTile / HubSectionHeader / HubInfoLine / HubChoiceChip / HubAmountField
//   amountToSendText / amountKeyboardType / amountInputFormatters / pctText
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/network/api_client.dart';
import '../../core/network/endpoints.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import 'agent_request_sheets.dart';
import 'bank_deposit_sheet.dart';
import 'payment_methods_page.dart';
import 'redeem_requests_page.dart';

// ============================================================
// الورقة: مركز تغذية الحساب
// v16.5.1 (احتياط الأدمن): تتحقق أولاً من /settings/public — إذا أوقفت
// الإدارة التغذية مؤقتاً تظهر لافتة «نقدي فقط» وتُقفل قنوات التغذية
// ============================================================
void showFundingHubSheet(BuildContext context) {
  A2ZBottomSheet.show(
    context: context,
    title: 'تغذية الحساب',
    subtitle: 'اختر القناة — أول ما تختار تظهر لك القوائم والحسابات',
    titleIcon: Icons.add_card_rounded,
    builder: (sheetCtx) {
      // يُغلق المركز ثم يُفتح الورقة/الصفحة التالية على سياق الصفحة الأصلية
      void go(VoidCallback action) {
        Navigator.pop(sheetCtx);
        if (context.mounted) action();
      }

      return FutureBuilder<Map<String, dynamic>?>(
        future: _fetchOpsFlags(),
        builder: (ctx, snap) {
          final flags = snap.data;
          final bool topupDisabled =
              flags != null && flags['opsTopupEnabled'] == false;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),

              // ===== لافتة احتياط الأدمن: التغذية موقوفة مؤقتاً — نقدي فقط =====
              if (topupDisabled) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: A2Z.badSoftOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: A2Z.destructiveOf(context).withValues(alpha: 0.5),
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.do_not_disturb_on_rounded,
                        color: A2Z.destructiveOf(context),
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'التغذية موقوفة مؤقتاً — الدفع نقدي فقط',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                                color: A2Z.destructiveOf(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'أوقفت الإدارة تغذية الحساب مؤقتاً احتياطاً. لا يمكن التغذية عبر الوكيل أو البنك أو المحفظة الإلكترونية حالياً — الشراء والدفع يعملان نقداً كالمعتاد.',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: A2Z.inkSoftOf(context),
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // v16.9.7 (REQ العميل — «هذي اهم شي»): التغذية الفورية من حساباتك
              // المرتبطة (كريمي • وان كاش • جيب • جوالي) — أمر تحويل لحظي بضغطة
              HubTile(
                hero: true,
                icon: Icons.bolt_rounded,
                tint: A2Z.okOf(context),
                title: 'فوري من حساباتي المرتبطة',
                sub:
                    'وان كاش • جيب • جوالي • كريمي — أمر تحويل لحظي بضغطة واحدة',
                onTap: () => go(() => showInstantLinkedAccountsSheet(context)),
              ),
              HubTile(
                hero: true,
                icon: Icons.storefront_rounded,
                tint: A2Z.okOf(context),
                title: 'عبر وكيل',
                sub: topupDisabled
                    ? 'موقوفة مؤقتاً من الإدارة'
                    : 'يظهر لك الوكلاء ومتاح كل وكيل للتغذية',
                enabled: !topupDisabled,
                onTap: topupDisabled
                    ? null
                    : () => go(() => showAgentFundRequestSheet(context)),
              ),
              HubTile(
                hero: true,
                icon: Icons.account_balance_rounded,
                tint: A2Z.infoOf(context),
                title: 'عبر بنك',
                sub: topupDisabled
                    ? 'موقوفة مؤقتاً من الإدارة'
                    : 'تظهر لك حسابات المنصة داخل البنوك',
                enabled: !topupDisabled,
                onTap: topupDisabled
                    ? null
                    : () =>
                          go(() => showBankDepositSheet(context, kind: 'BANK')),
              ),
              HubTile(
                hero: true,
                icon: Icons.smartphone_rounded,
                tint: A2Z.warnOf(context),
                title: 'عبر محفظة إلكترونية',
                sub: topupDisabled
                    ? 'موقوفة مؤقتاً من الإدارة'
                    : 'تظهر لك محافظ المنصة',
                enabled: !topupDisabled,
                onTap: topupDisabled
                    ? null
                    : () => go(
                        () => showBankDepositSheet(context, kind: 'EWALLET'),
                      ),
              ),
              const SizedBox(height: 2),
              // v16.9.3 (REQ العميل): حُذف رابط «من جيب آخر لديك (تبديل فوري)» —
              // التغذية من جيب إلى جيب ليست جزءاً من نظام التغذية الخارجي؛
              // تبديل العملات بين الجيوب له زره «تبديل عملة» في الشريط السفلي
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 2,
                runSpacing: 0,
                children: [
                  if (!topupDisabled)
                    TextButton.icon(
                      onPressed: () => go(
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const RedeemAndDepositsPage(),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: const Text(
                        'مطالباتي السابقة',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              HubInfoLine(
                icon: topupDisabled
                    ? Icons.shield_rounded
                    : Icons.verified_user_rounded,
                text: topupDisabled
                    ? 'وضع النقدي فقط (احتياط الإدارة) — تُعاد كل القنوات فور تفعيل التغذية من الإدارة'
                    : 'المطابقة بالاسم الرباعي ورقم الهاتف + رقم العملية — ثم تحقق بشري قبل إصدار الرصيد',
              ),
            ],
          );
        },
      );
    },
  );
}

/// قراءة أعلام التشغيل العامة (بلا مصادقة إلزامية) — الفشل يعني «مفعّلة»
/// لأن الحارس الحقيقي داخل معاملة كل عملية على الخادم
Future<Map<String, dynamic>?> _fetchOpsFlags() async {
  try {
    final res = await ApiClient.instance.get(Endpoints.settingsPublic);
    return res;
  } catch (_) {
    return null;
  }
}

// ============================================================
// v16.9.7 (REQ العميل — «هذي اهم شي»): الورقة الفورية من الحسابات المرتبطة
// «اول ما افعل دفع من ون كاش السيرفر يرسل امر الى هناك انه العميل حوّل من
//  محفظته الى حساب المنصة — والسيرفر يصدر نقاط تتحول فوراً لحسابه»
// تعرض الحسابات المرتبطة فقط (LINKED) — الضغط عليها يطلب المبلغ وينفذ
// أمر التحويل لحظياً بلا إدخال بيانات الحساب إطلاقاً.
// ============================================================
Future<void> showInstantLinkedAccountsSheet(BuildContext context) async {
  final app = context.read<AppState>();
  // v16.9.13 (إصلاح P0 — «يظل يدور»): فشل القراءة لم يعد يترك linked=null
  // فيبقى السبينر للأبد — نُميّز الحالة: فشل تحميل ← بطاقة خطأ مع إعادة
  // محاولة، لا حسابات مرتبطة ← الحالة الفارغة الموجهة، وفيها ← القائمة
  List<PaymentMethod> linked = const [];
  bool loadFailed = false;
  try {
    final all = await app.fin.listPaymentMethods(app.me!.id);
    linked = all.where((m) => m.isLinked).toList();
  } catch (_) {
    loadFailed = true;
  }

  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (ctx, scrollCtrl) => Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
            decoration: BoxDecoration(
              color: Theme.of(ctx).scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: A2Z.okOf(ctx).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.bolt_rounded,
                        color: A2Z.okOf(ctx),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'دفع وتغذية فورية',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            'اختر حسابك المرتبط — أمر تحويل لحظي بضغطة بلا إدخال بيانات',
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (loadFailed)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 44,
                          color: A2Z.destructiveOf(ctx),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'تعذر قراءة حساباتك المحفوظة',
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'حدث خطأ أثناء قراءة قاعدة الحسابات على الجهاز — أعد المحاولة أو افتح «حساباتي» للتأكد',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11.5,
                            height: 1.6,
                            color: A2Z.ink3Of(ctx),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (!context.mounted) return;
                            showInstantLinkedAccountsSheet(
                              context,
                            ); // إعادة المحاولة فوراً
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text(
                            'إعادة المحاولة',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (linked.isEmpty)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.link_off_rounded,
                          size: 44,
                          color: A2Z.ink3Of(ctx),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'ما عندك حسابات مرتبطة بعد',
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'أضف حسابك (وان كاش • جيب • جوالي • كريمي) واربطه بكود التحقق أو عبر API — ثم الدفع منه فوري',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11.5,
                            height: 1.6,
                            color: A2Z.ink3Of(ctx),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const PaymentMethodsPage(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.add_card_rounded, size: 18),
                          label: const Text(
                            'أضف واربط حسابك',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      children: [
                        for (final pm in linked)
                          GestureDetector(
                            onTap: () => _instantAmountFlow(context, ctx, pm),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Theme.of(ctx).colorScheme.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: A2Z.okOf(ctx).withValues(alpha: 0.4),
                                  width: 1.3,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: A2Z
                                          .okOf(ctx)
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      pm.kind == 'BANK'
                                          ? Icons.account_balance_rounded
                                          : Icons
                                                .account_balance_wallet_rounded,
                                      color: A2Z.okOf(ctx),
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          pm.providerName,
                                          style: const TextStyle(
                                            fontFamily: 'A2Z',
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          '${pm.linkMethod == 'API' ? 'ربط API مباشر' : 'ربط بكود التحقق'} • ${pm.maskedNumber} • ${pm.currency}',
                                          style: TextStyle(
                                            fontFamily: 'A2Z',
                                            fontSize: 10.5,
                                            color: A2Z.ink3Of(ctx),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_left_rounded,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                HubInfoLine(
                  icon: Icons.shield_rounded,
                  text:
                      'السيرفر يرسل أمر التحويل للمحفظة — تحول المال لحظياً لحساب المنصة وتُصدر نقاطك فوراً في جيبك',
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// تدخل المبلغ وتنفذ أمر التحويل الفوري من الحساب المرتبط
Future<void> _instantAmountFlow(
  BuildContext pageCtx,
  BuildContext sheetCtx,
  PaymentMethod pm,
) async {
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  await showModalBottomSheet(
    context: sheetCtx,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bolt_rounded, color: A2Z.okOf(ctx), size: 22),
                const SizedBox(width: 8),
                Text(
                  'مبلغ العملية من ${pm.providerName}',
                  style: const TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الحساب: ${pm.maskedNumber} • ${pm.currency} — مرتبط ومفعّل للدفع الفوري',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11,
                color: A2Z.ink3Of(ctx),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: amountCtrl,
              keyboardType: amountKeyboardType(pm.currency),
              inputFormatters: amountInputFormatters(pm.currency),
              decoration: InputDecoration(
                labelText: 'المبلغ (${pm.currency})',
                hintText: '0.00',
                prefixIcon: const Icon(Icons.payments_rounded),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: 'الغرض (اختياري — تغذية / دفع / استرداد)',
                prefixIcon: const Icon(Icons.edit_note_rounded),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.okOf(ctx),
                foregroundColor: Theme.of(ctx).brightness == Brightness.dark
                    ? Colors.black
                    : Colors.white,
              ),
              icon: const Icon(Icons.bolt_rounded, size: 18),
              label: const Text(
                'أرسل أمر التحويل الفوري',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                ),
              ),
              onPressed: () async {
                final v = double.tryParse(amountCtrl.text.replaceAll(',', ''));
                if (v == null || v <= 0) {
                  toast(ctx, 'أدخل مبلغاً صحيحاً', error: true);
                  return;
                }
                final app = ctx.read<AppState>();
                final r = await app.fin.instantPayViaLinked(
                  userId: app.me!.id,
                  paymentMethodId: pm.id,
                  amount: (v * 100).round(),
                  note: noteCtrl.text,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (r.ok) Navigator.pop(sheetCtx);
                toast(pageCtx, r.message, error: !r.ok);
                if (r.ok) pageCtx.read<AppState>().bump();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

// ============================================================
// أدوات مشتركة لمركز العمليات المالية
// ============================================================

/// نص المبلغ المُرسل للخادم من الوحدات الصغرى — YER بلا كسور، وباقي العملات بمنزلتين
String amountToSendText(int minor, String cur) {
  final dec = Money.inputDecimals(cur);
  return dec == 0
      ? (minor ~/ 100).toString()
      : (minor / 100).toStringAsFixed(dec);
}

/// لوحة مفاتيح المبلغ حسب العملة — YER أرقام صحيحة فقط (REQ العميل 30/11: لا «سنتات» في الريال)
TextInputType amountKeyboardType(String cur) => Money.inputDecimals(cur) == 0
    ? TextInputType.number
    : const TextInputType.numberWithOptions(decimal: true);

/// قصر الإدخال على الأرقام فقط في YER، أو أرقام وفاصلة عشرية في بقية العملات
List<TextInputFormatter> amountInputFormatters(String cur) => [
  FilteringTextInputFormatter.allow(
    Money.inputDecimals(cur) == 0 ? RegExp(r'\d') : RegExp(r'[\d.,]'),
  ),
];

/// نسبة مئوية من الخادم (نص/رقم) بصيغة قصيرة: 0 → «0»، 1.50 → «1.5»
String pctText(dynamic v) {
  final d = double.tryParse('${v ?? 0}'.replaceAll(',', '')) ?? 0;
  if (d == d.truncateToDouble()) return d.toInt().toString();
  return d
      .toStringAsFixed(2)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '');
}

/// تسمية طريقة الدفع/الاستلام بالعربية
String methodLabelAr(String method) => switch (method.toUpperCase()) {
  'CASH' => 'نقداً بيد اليد',
  'BANK' => 'تحويل بنكي',
  _ => 'محفظة إلكترونية',
};

/// تسمية طريقة الاستلام في الاسترداد (بنكي / محفظة إلكترونية)
String redeemMethodLabelAr(String method) =>
    method.toUpperCase() == 'BANK' ? 'بنكي' : 'محفظة إلكترونية';

/// حقل مبلغ موحّد: اتجاه LTR، أرقام فقط في YER، وصفّ منسّق بالعملة
class HubAmountField extends StatelessWidget {
  final TextEditingController controller;
  final String currency;
  final String? label;
  final String? hint;
  final String? helperText;
  final ValueChanged<String>? onChanged;
  final Widget? prefixIcon;

  const HubAmountField({
    super.key,
    required this.controller,
    required this.currency,
    this.label,
    this.hint,
    this.helperText,
    this.onChanged,
    this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textDirection: TextDirection.ltr,
      keyboardType: amountKeyboardType(currency),
      inputFormatters: amountInputFormatters(currency),
      onChanged: onChanged,
      style: const TextStyle(
        fontFamily: 'A2Z',
        fontWeight: FontWeight.w900,
        fontSize: 15,
      ),
      decoration: InputDecoration(
        labelText: label ?? 'المبلغ ($currency)',
        hintText: hint,
        helperText: helperText,
        helperMaxLines: 3,
        prefixIcon: prefixIcon ?? const Icon(Icons.payments_rounded),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

// ============================================================
// مكوّنات مركز «المزيد» — بلاطة عملية / عنوان قسم / سطر معلومة / شارة اختيار
// ============================================================

/// بلاطة عملية: أيقونة في صندوق ملوّن + عنوان + وصف + سهم متابعة
class HubTile extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final String title;
  final String? sub;
  final VoidCallback? onTap;
  final bool hero; // البلاطة الرئيسية للقسم: أكبر وبتظليل لوني
  final bool enabled; // v16.5.1: تعطيل البلاطة عند إيقاف القناة من الإدارة

  const HubTile({
    super.key,
    required this.icon,
    required this.tint,
    required this.title,
    this.sub,
    required this.onTap,
    this.hero = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final double radius = hero ? 18 : 14;
    final Color effectiveTint = enabled ? tint : cs.onSurfaceVariant;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: hero ? effectiveTint.withValues(alpha: 0.08) : cs.surface,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(radius),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: hero ? 16 : 12,
                vertical: hero ? 16 : 12,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: hero
                      ? effectiveTint.withValues(alpha: 0.45)
                      : cs.outline.withValues(alpha: 0.7),
                  width: hero ? 1.4 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: hero ? 48 : 40,
                    height: hero ? 48 : 40,
                    decoration: BoxDecoration(
                      color: effectiveTint.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(hero ? 14 : 12),
                    ),
                    child: Icon(
                      icon,
                      size: hero ? 24 : 20,
                      color: effectiveTint,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: hero ? 15 : 13,
                            fontWeight: hero
                                ? FontWeight.w900
                                : FontWeight.w800,
                            color: enabled ? cs.onSurface : cs.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                        if (sub != null && sub!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            sub!,
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: hero ? 11.5 : 10.5,
                              color: cs.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (!enabled)
                    Icon(
                      Icons.lock_rounded,
                      color: cs.onSurfaceVariant,
                      size: 20,
                    )
                  else
                    Icon(
                      Icons.chevron_left_rounded,
                      color: cs.onSurfaceVariant,
                      size: 22,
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

/// عنوان قسم صغير داخل ورقة «المزيد»
class HubSectionHeader extends StatelessWidget {
  final String title;
  const HubSectionHeader(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: cs.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: A2Z.ink3Of(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر معلومة ملوّن صغير أسفل الورقة
class HubInfoLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? tint;
  const HubInfoLine({
    super.key,
    required this.icon,
    required this.text,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = tint ?? cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شارة اختيار (عملة / طريقة دفع) — مفعّلة بلون العلامة
class HubChoiceChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  const HubChoiceChip({
    super.key,
    required this.label,
    this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = active ? cs.onPrimary : cs.onSurfaceVariant;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? cs.primary : cs.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active ? cs.primary : cs.outline.withValues(alpha: 0.8),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
