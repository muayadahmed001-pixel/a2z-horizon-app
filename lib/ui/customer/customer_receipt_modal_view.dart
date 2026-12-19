// ============================================================
// A2Z HORIZON — إيصال العملية المالية وتفاصيل القيد (مطابقة Next.js 1:1)
// client-ops.tsx: ReceiptModal + EntryDetailsSheet + bits.tsx: SuccessReceipt
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/format.dart';
import '../../core/theme.dart';

/// نافذة إيصال وتفاصيل العملية المالية القيادية
class FinancialReceiptModal extends StatelessWidget {
  final String entryCode;
  final String title;
  final int amountMinor;
  final String currency;
  final String opType;
  final String? fromAccount;
  final String? toAccount;
  final String? note;
  final String dateIso;
  final bool isDebit;

  const FinancialReceiptModal({
    super.key,
    required this.entryCode,
    required this.title,
    required this.amountMinor,
    this.currency = 'YER',
    required this.opType,
    this.fromAccount,
    this.toAccount,
    this.note,
    required this.dateIso,
    this.isDebit = false,
  });

  void _copy(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم نسخ $label: $text', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
        backgroundColor: A2Z.primaryOf(context),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// نسخ نص الإيصال كاملاً إلى الحافظة وإخبار المستخدم بصدق (نسخ فقط — لا ادعاء مشاركة واتساب)
  void _copyReceipt(BuildContext context, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('تم النسخ — شاركه حيث تريد', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
        backgroundColor: A2Z.primaryOf(context),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amountFormatted = Money.fmt(amountMinor, withSymbol: true, cur: currency);

    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // مقبض الورقة
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: A2Z.lineOf(context),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // دائرة علامة الصح الخضراء المتوهجة
            Center(
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [A2Z.okOf(context), A2Z.okOf(context).withValues(alpha: 0.78)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: A2Z.okOf(context).withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.check_rounded,
                  color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                  size: 38,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // العنوان
            Text(
              title,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                color: A2Z.inkOf(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),

            // المبلغ الإجمالي
            Text(
              '${isDebit ? '-' : '+'} $amountFormatted',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: isDebit ? A2Z.destructiveOf(context) : A2Z.okOf(context),
              ),
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(height: 16),

            // بطاقة تفاصيل القيد المحاسبي
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Column(
                children: [
                  _buildDetailRow(context, 
                    label: 'رقم القيد المرجعي',
                    value: entryCode,
                    trailing: InkWell(
                      onTap: () => _copy(context, entryCode, 'رقم القيد'),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Icon(Icons.copy_rounded, size: 15, color: A2Z.primaryOf(context)),
                      ),
                    ),
                  ),
                  Divider(height: 16, color: A2Z.lineOf(context)),
                  _buildDetailRow(context, label: 'نوع العملية', value: opType),
                  if (fromAccount != null) ...[
                    Divider(height: 16, color: A2Z.lineOf(context)),
                    _buildDetailRow(context, label: 'من حساب', value: fromAccount!),
                  ],
                  if (toAccount != null) ...[
                    Divider(height: 16, color: A2Z.lineOf(context)),
                    _buildDetailRow(context, label: 'إلى حساب', value: toAccount!),
                  ],
                  if (note != null && note!.isNotEmpty) ...[
                    Divider(height: 16, color: A2Z.lineOf(context)),
                    _buildDetailRow(context, label: 'البيان / الملاحظة', value: note!),
                  ],
                  Divider(height: 16, color: A2Z.lineOf(context)),
                  _buildDetailRow(context, label: 'تاريخ وتوقيت العملية', value: Dates.fmtFull(dateIso)),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ختم القاعدة الذهبية
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: A2Z.infoSoftOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded, size: 20, color: A2Z.infoOf(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'قيد محاسبي مزدوج متوازن وموثق',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'تمت مطابقة القيد المزدوج بنجاح ✓',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: A2Z.inkSoftOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // زران: تم ونسخ الإيصال (نسخ حقيقي للحافظة — التسمية صادقة بلا ادعاء مشاركة)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final summary = 'إيصال A2Z\nرقم القيد: $entryCode\nالعملية: $opType\nالمبلغ: $amountFormatted\nالتاريخ: ${Dates.fmtFull(dateIso)}';
                      _copyReceipt(context, summary);
                    },
                    icon: const Icon(Icons.copy_outlined, size: 17),
                    label: const Text('نسخ الإيصال', style: TextStyle(fontFamily: 'A2Z', fontSize: 13, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      side: BorderSide(color: A2Z.lineOf(context)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: A2Z.primaryOf(context),
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('تم', style: TextStyle(fontFamily: 'A2Z', fontSize: 14, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, {required String label, required String value, Widget? trailing}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: A2Z.inkSoftOf(context),
          ),
        ),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: A2Z.inkOf(context),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// دالة لفتح نافذة الإيصال المالي
void showFinancialReceiptModal(
  BuildContext context, {
  required String entryCode,
  required String title,
  required int amountMinor,
  String currency = 'YER',
  required String opType,
  String? fromAccount,
  String? toAccount,
  String? note,
  required String dateIso,
  bool isDebit = false,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => FinancialReceiptModal(
      entryCode: entryCode,
      title: title,
      amountMinor: amountMinor,
      currency: currency,
      opType: opType,
      fromAccount: fromAccount,
      toAccount: toAccount,
      note: note,
      dateIso: dateIso,
      isDebit: isDebit,
    ),
  );
}
