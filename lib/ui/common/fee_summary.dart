// ============================================================
// A2Z HORIZON — مكونات مالية مشتركة (REQ العميل 30/11)
//  • FeeBreakdownCard: تفصيل الرسوم (الإجمالي / رسوم المنصة / عمولة الوكيل / الصافي)
//    «يحسب نسبة العمولة ويطلع له كم بيحصل وكم رسوم التسوية»
//  • LimitBadge: المتاح للتغذية/الاسترداد بجانب كل وكيل
//  • PlatformAccountCard: حساب المنصة (بنك/محفظة) الذي يحوّل إليه العميل
//  • NameMatchNotice: قاعدة مطابقة الاسم الرباعي + رقم الهاتف
//  • StatusPill: حالة الطلب (PENDING/APPROVED/…) بتسميات عربية
// ============================================================
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import 'deluxe_feedback.dart';

/// صياغة موحّدة للمبالغ القادمة من الخادم (نصوص عشرية) حسب العملة — YER بلا كسور
String feeAmt(dynamic v, String currency) => ServerAmt.withCur((v ?? '0').toString(), currency);

class FeeLine {
  final String label;
  final String value;
  final bool emphasized;
  final bool negative;
  const FeeLine(this.label, this.value, {this.emphasized = false, this.negative = false});
}

class FeeBreakdownCard extends StatelessWidget {
  final String title;
  final List<FeeLine> lines;
  final String? footnote;
  final IconData icon;
  const FeeBreakdownCard({super.key, required this.title, required this.lines, this.footnote, this.icon = Icons.receipt_long_rounded});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: cs.onSurface)),
            ],
          ),
          const SizedBox(height: 10),
          ...lines.map(
            (l) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(l.label, style: TextStyle(fontSize: 12.5, color: l.emphasized ? cs.onSurface : cs.onSurfaceVariant, fontWeight: l.emphasized ? FontWeight.w900 : FontWeight.w600))),
                  Text(
                    l.value,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: l.emphasized ? 14.5 : 13,
                      fontWeight: FontWeight.w900,
                      color: l.emphasized ? cs.primary : (l.negative ? A2Z.destructiveOf(context) : cs.onSurface),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (footnote != null) ...[
            const SizedBox(height: 8),
            Text(footnote!, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.4)),
          ],
        ],
      ),
    );
  }
}

/// شارة «المتاح للتغذية/الاسترداد» لكل وكيل وعملة
class LimitBadge extends StatelessWidget {
  final String label;
  final String value; // null → «غير محدود»
  final bool unlimited;
  final bool zero;
  const LimitBadge({super.key, required this.label, required this.value, this.unlimited = false, this.zero = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = zero ? A2Z.destructiveOf(context) : (unlimited ? cs.onSurfaceVariant : A2Z.okOf(context));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
      child: Text(
        '$label: ${unlimited ? 'غير محدود' : value}',
        textDirection: TextDirection.rtl,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color),
      ),
    );
  }
}

/// حساب المنصة (بنك/محفظة) — بطاقة نسخ رقم الحساب
class PlatformAccountCard extends StatelessWidget {
  final Map<String, dynamic> a;
  final bool selected;
  final String currency;
  final VoidCallback? onTap;
  const PlatformAccountCard({super.key, required this.a, required this.selected, required this.currency, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isBank = (a['kind'] ?? 'BANK').toString() == 'BANK';
    final number = (a['accountNumber'] ?? '').toString();
    final iban = (a['iban'] ?? '').toString();
    final wallet = (a['walletNumber'] ?? '').toString();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? cs.primary.withValues(alpha: 0.06) : cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? cs.primary : cs.outline.withValues(alpha: 0.7), width: selected ? 1.6 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // v16.42: شارة وسيلة التمويل — كانت تركيبة دخيلة (تيل 0F766E للبنك / كهرمان B45309 للمحفظة)؛
                // هوية A2Z: الأزرق الملكي للبنك (مؤسسة) وذهب الهوية الداكن للمحفظة (نقود).
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: (isBank ? A2Z.primary : A2Z.goldDark).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
                  child: Icon(isBank ? Icons.account_balance_rounded : Icons.smartphone_rounded, color: isBank ? A2Z.primary : A2Z.goldDark, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${a['providerName']}', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: cs.onSurface)),
                      Text(isBank ? 'حساب بنكي — $currency' : 'محفظة إلكترونية — $currency', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: selected ? cs.primary : cs.outline, size: 22),
              ],
            ),
            const SizedBox(height: 10),
            _copyRow(context, 'اسم صاحب الحساب', '${a['holderName'] ?? ''}', Icons.badge_outlined),
            _copyRow(context, 'رقم الحساب', number, isBank ? Icons.numbers_rounded : Icons.wallet_rounded),
            if (iban.isNotEmpty) _copyRow(context, 'IBAN', iban, Icons.credit_card_rounded),
            if (wallet.isNotEmpty) _copyRow(context, 'رقم المحفظة', wallet, Icons.smartphone_rounded),
            if ((a['note'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('${a['note']}', style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.4)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _copyRow(BuildContext context, String label, String value, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 14, color: cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Text('$label: ', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          Expanded(child: Text(value, textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w900, color: cs.onSurface))),
          GestureDetector(
            onTap: () => A2ZToast.show(context, 'نُسخ $label', type: ToastType.success),
            child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.copy_rounded, size: 15, color: cs.primary)),
          ),
        ],
      ),
    );
  }
}

/// قاعدة مطابقة الاسم الرباعي + رقم الهاتف (عميل ↔ وكيل ↔ بنك)
class NameMatchNotice extends StatelessWidget {
  final bool compact;
  const NameMatchNotice({super.key, this.compact = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // v16.42: بطاقة التنبيه — كانت عائلة كهرمان Tailwind دخيلة
        // (FFFBEB/FCD34D/B45309/92400E)؛ عائلة تحذير الهوية warn/warnSoft.
        color: A2Z.warnSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.warn.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.policy_rounded, size: 18, color: A2Z.warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              compact
                  ? 'حوّل من حساب باسمك أنت (الاسم الرباعي كما في المنصة) — اسم مختلف في السند يعرّض الطلب للرفض.'
                  : 'قاعدة المطابقة: اسم المُحوِّل في السند/الإيصال يجب أن يطابق اسمك الرباعي المسجل ورقم هاتفك. التحويل من حساب شخص آخر يُرفض، والوكيل الذي يقبله يُوقف أو يُغرَّم.',
              style: const TextStyle(fontSize: 11.5, color: A2Z.warn, height: 1.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// حالة طلب بتسمية عربية موحّدة
class StatusPill extends StatelessWidget {
  final String status;
  const StatusPill(this.status, {super.key});

  static (String, Color) of(String s) => switch (s) {
        'PENDING' => ('بانتظار المراجعة', A2Z.warn), // v16.42: تحذير الهوية بدل كهرمان دخيل
        'MATCHED' => ('وُجدت حركة مطابقة — تحقق بشري', const Color(0xFF0369A1)),
        'CREDITED' || 'APPROVED' => ('نُفذت', const Color(0xFF047857)),
        'REJECTED' => ('مرفوضة', const Color(0xFFB91C1C)),
        'CANCELLED' => ('ملغاة', const Color(0xFF64748B)),
        _ => (s, const Color(0xFF475569)),
      };

  @override
  Widget build(BuildContext context) {
    final (label, color) = of(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: color)),
    );
  }
}
