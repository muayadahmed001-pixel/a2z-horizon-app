// ============================================================
// A2Z HORIZON — ورقة تخصيص العملة (v16.8 — REQ العميل)
// «قفل العملة للمستخدم: يستطيع المستخدم تغيير رمز العملة إلى ما
// يشاء (مثلاً يريال اليمن بدل الدولار)» — لكل عملة من عملات المنصة
// يمكن تغيير الاسم المعروض والرمز المعروض (مثال: YER → «بيتافلكس»
// برمز «بف») ويعاد التخصيص للرسمي بضغطة. لا يغيّر الوحدة المالية
// المخزنة إطلاقاً — تغيير عرض فقط يطبق على التطبيق كله.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/currency_prefs.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';

/// فتح ورقة تخصيص العملة من الإعدادات أو من أي مكان آخر
Future<void> showCurrencyCustomizeSheet(BuildContext context) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _CurrencyCustomizeSheet(),
  );
}

class _CurrencyCustomizeSheet extends StatefulWidget {
  const _CurrencyCustomizeSheet();

  @override
  State<_CurrencyCustomizeSheet> createState() => _CurrencyCustomizeSheetState();
}

class _CurrencyCustomizeSheetState extends State<_CurrencyCustomizeSheet> {
  String _selected = 'YER';
  final _nameCtrl = TextEditingController();
  final _symbolCtrl = TextEditingController();
  bool _saving = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _loadSelected();
  }

  void _loadSelected() {
    _nameCtrl.text = Currencies.isCustomized(_selected) && Currencies.nameOf(_selected) != (Currencies.names[_selected] ?? _selected)
        ? Currencies.nameOf(_selected)
        : '';
    _symbolCtrl.text = Currencies.isCustomized(_selected) && Currencies.symbolOf(_selected) != (Currencies.symbols[_selected] ?? _selected)
        ? Currencies.symbolOf(_selected)
        : '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _symbolCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({required bool reset}) async {
    setState(() {
      _saving = true;
      _notice = null;
    });
    await CurrencyPrefs.save(
      _selected,
      name: reset ? null : _nameCtrl.text,
      symbol: reset ? null : _symbolCtrl.text,
    );
    // إشعار النظام بإعادة البناء (تنسيق المبالغ يقرأ Currencies مباشرة)
    if (mounted) {
      context.read<AppState>().notifyUiChanged();
      setState(() {
        _saving = false;
        _notice = reset ? 'أعيدت العملة إلى الاسم والرمز الرسمي' : 'حُفظ التخصيص — سيظهر في كل مبالغ التطبيق';
        _loadSelected();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = A2Z.surfaceOf(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.currency_exchange_rounded, color: cs.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('تخصيص العملة',
                            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
                        Text(
                          'غيّر اسم ورمز عملتك كما تشاء — عرض فقط دون تغيير الأموال',
                          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ---------- اختيار العملة ----------
              // v16.4x: اختيار العملة في قائمة منسدلة بدل شرائح
              DropdownButtonFormField<String>(
                key: ValueKey('customize-currency-$_selected'),
                initialValue: _selected,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'اختيار العملة',
                  prefixIcon: const Icon(Icons.currency_exchange_rounded, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: [
                  for (final c in Currencies.all)
                    DropdownMenuItem(
                      value: c,
                      child: Row(children: [
                        Icon(Icons.monetization_on_rounded, size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$c • ${Currencies.nameOf(c)}${Currencies.isCustomized(c) ? ' ✓' : ''}',
                            style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ]),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _selected = v;
                    _notice = null;
                    _loadSelected();
                  });
                },
              ),
              const SizedBox(height: 14),

              // ---------- نموذج التخصيص ----------
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'العملة المختارة: ${Currencies.nameOf(_selected)} (${Currencies.symbolOf(_selected)})',
                      style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _nameCtrl,
                      maxLength: 24,
                      decoration: InputDecoration(
                        labelText: 'الاسم المعروض (مثال: بيتافلكس)',
                        hintText: 'اتركه فارغاً لإبقاء: ${Currencies.names[_selected] ?? _selected}',
                        counterText: '',
                        prefixIcon: const Icon(Icons.label_outline_rounded, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _symbolCtrl,
                      maxLength: 6,
                      decoration: InputDecoration(
                        labelText: 'الرمز المعروض (مثال: بف)',
                        hintText: 'اتركه فارغاً لإبقاء: ${Currencies.symbols[_selected] ?? _selected}',
                        counterText: '',
                        prefixIcon: const Icon(Icons.sell_outlined, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _saving ? null : () => _save(reset: false),
                            icon: _saving
                                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary))
                                : const Icon(Icons.check_rounded, size: 18),
                            label: const Text('حفظ التخصيص', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _saving ? null : () => _save(reset: true),
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                          child: const Text('إعادة للرسمي', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ---------- معاينة حية ----------
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: isDark ? 0.18 : 0.07),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.visibility_rounded, size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'معاينة: 12,500 ${Currencies.symbolOf(_selected)} — رصيد جيبك يظهر هكذا في كل الشاشات',
                        style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),

              if (_notice != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: A2Z.okSoftOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, size: 16, color: A2Z.okOf(context)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_notice!,
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
