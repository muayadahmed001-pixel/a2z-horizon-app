// ============================================================
// A2Z HORIZON — صفحة العملات الرئيسية: تخصيص + تفعيل (v16.9.7 — REQ العميل)
// «فلازم يكون في خيار تخصيص وتفعيل العملات الرئيسية — هاذيلا مفروض
//  يكونين منفصلات»:
//  • تخصيص العملات الرئيسية: تخصص عملة واحدة فقط (مثال ريال يمني قديم)
//    وتترك البقية فارغة عادي — وتضيف عملات جديدة متى شئت + تخصيص اسم
//    ورمز كل عملة كما تشاء
//  • تفعيل العملات الرئيسية: من عملاتك المخصصة تفعّل أيها يُستخدم
//    للدفع منه (مثال: تفعل الدولار فتدفع منه مباشرة)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/currency_prefs.dart';
import '../../core/theme.dart';
import '../../core/wallet_currency_prefs.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

/// فتح صفحة العملات الرئيسية من الإعدادات أو من شاشة المصارفة
Future<void> openCurrencyHubPage(BuildContext context) async {
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const CurrencyHubPage()),
  );
}

class CurrencyHubPage extends StatefulWidget {
  const CurrencyHubPage({super.key});

  @override
  State<CurrencyHubPage> createState() => _CurrencyHubPageState();
}

class _CurrencyHubPageState extends State<CurrencyHubPage> {
  @override
  void initState() {
    super.initState();
    // مزامنة الاسم/الرمز المعروض مع CurrencyPrefs (يطبق على كل المبالغ)
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDisplayOverrides());
  }

  /// تطبيق أسماء/رموز العملات المخصصة على نظام العرض العام
  void _syncDisplayOverrides() {
    for (final mc in WalletCurrencyPrefs.items) {
      Currencies.setCustom(mc.code, name: mc.customName, symbol: mc.customSymbol);
    }
  }

  Future<void> _persistDisplay(String code) async {
    final mc = WalletCurrencyPrefs.itemOf(code);
    await CurrencyPrefs.save(
      code,
      name: mc?.customName,
      symbol: mc?.customSymbol,
    );
    if (mounted) context.read<AppState>().notifyUiChanged();
  }

  // ================= (تخصيص 1) إضافة عملة رئيسية =================
  // v16.9.13 (REQ العميل «يجب ان استطيع اضافة اي عمله اكتبها مثلا»):
  // besides الكتالوج الجاهز — نموذج عملة مخصصة يكتبها المستخدم بنفسه
  // (كود + اسم + رمز) فتصبح عملة رئيسية كاملة الصلاحيات في محفظته
  Future<void> _openAddSheet() async {
    final unassigned = [for (final e in MainCurrencyCatalog.entries) if (!WalletCurrencyPrefs.isAssigned(e.code)) e];
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final symbolCtrl = TextEditingController();
    String? customError;
    bool adding = false;

    Future<bool> addCustom(StateSetter setS) async {
      final code = codeCtrl.text.trim().toUpperCase();
      final name = nameCtrl.text.trim();
      final symbol = symbolCtrl.text.trim();
      // تحقق فوري — رسائل عربية واضحة بلا إغلاق الورقة
      if (name.isEmpty) {
        setS(() => customError = 'اكتب اسم العملة (مثال: ريال يمني جديد أو دينار عراقي)');
        return false;
      }
      if (code.isNotEmpty && !RegExp(r'^[A-Z0-9\-]{2,8}$').hasMatch(code)) {
        setS(() => customError = 'الرمز اللاتيني: حروف إنجليزية/أرقام من 2 إلى 8 خانات (مثال: IQD أو YER-N)');
        return false;
      }
      setS(() {
        adding = true;
        customError = null;
      });
      // رمز تلقائي فريد إذا تُرك فارغاً — CUR1 / CUR2 …
      String finalCode = code;
      var n = 1;
      while (finalCode.isEmpty || WalletCurrencyPrefs.isAssigned(finalCode)) {
        finalCode = 'CUR$n';
        n++;
      }
      await WalletCurrencyPrefs.assign(
        finalCode,
        customName: name,
        customSymbol: symbol.isEmpty ? null : symbol,
        activeForPayment: true,
      );
      // مزامنة الاسم/الرمز المعروض على كل مبالغ التطبيق
      await CurrencyPrefs.save(finalCode, name: name, symbol: symbol.isEmpty ? null : symbol);
      if (mounted) context.read<AppState>().notifyUiChanged();
      if (mounted) setState(() {});
      return true;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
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
                        color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.add_circle_outline_rounded, color: Theme.of(ctx).colorScheme.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('إضافة عملة رئيسية',
                              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
                          Text('أضف عملة لمحفظتك — بتخصص عملة واحدة والبقية فارغة عادي',
                              style: TextStyle(fontFamily: 'A2Z', fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (unassigned.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: A2Z.okSoftOf(ctx),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 18, color: A2Z.okOf(ctx)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('أضفت كل العملات المتاحة بالكتالوج',
                              style: TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.okOf(ctx))),
                        ),
                      ],
                    ),
                  )
                else
                  ...unassigned.map((e) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).colorScheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Theme.of(ctx).colorScheme.outlineVariant.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Text(e.flag, style: const TextStyle(fontSize: 22)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.name,
                                      style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13)),
                                  Text(e.code, style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(ctx))),
                                ],
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: () async {
                                await WalletCurrencyPrefs.assign(e.code);
                                Navigator.pop(ctx);
                                if (mounted) setState(() {});
                              },
                              icon: const Icon(Icons.add_rounded, size: 16),
                              // v16.20: تسمية واضحة لكل زر (كانت «إضافة» ×4 بلا تمييز في شجرة الدلالة)
                              label: Text('إضافة ${e.code}', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ),
                      )),
                // ---------- عملة مخصصة يكتبها المستخدم بنفسه (v16.9.13) ----------
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Theme.of(ctx).colorScheme.outlineVariant.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.edit_note_rounded, size: 18, color: Theme.of(ctx).colorScheme.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'أو أضف أي عملة تكتبها بنفسك — اسم ورمز حسب رغبتك',
                              style: const TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nameCtrl,
                        maxLength: 24,
                        decoration: InputDecoration(
                          labelText: 'اسم العملة (اكتبه كما تريد — مثال: دينار عراقي)',
                          counterText: '',
                          prefixIcon: const Icon(Icons.label_outline_rounded, size: 20),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: codeCtrl,
                              maxLength: 8,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                labelText: 'الرمز اللاتيني (اختياري)',
                                hintText: 'IQD',
                                counterText: '',
                                prefixIcon: const Icon(Icons.sell_outlined, size: 20),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: symbolCtrl,
                              maxLength: 6,
                              decoration: InputDecoration(
                                labelText: 'رمز العرض (اختياري)',
                                hintText: 'د.ع',
                                counterText: '',
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (customError != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: A2Z.badSoftOf(ctx), borderRadius: BorderRadius.circular(10)),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline_rounded, size: 16, color: A2Z.destructiveOf(ctx)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(customError!,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.destructiveOf(ctx))),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: adding
                            ? null
                            : () async {
                                final ok = await addCustom(setS);
                                if (ok && ctx.mounted) Navigator.pop(ctx);
                              },
                        icon: adding
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.add_rounded, size: 18),
                        label: const Text('أضف هذه العملة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
                      ),
                    ],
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

  // ================= (تخصيص 2) تخصيص اسم ورمز العملة =================
  Future<void> _openRenameSheet(MainCurrency mc) async {
    final nameCtrl = TextEditingController(text: mc.customName ?? '');
    final symbolCtrl = TextEditingController(text: mc.customSymbol ?? '');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('تخصيص ${MainCurrencyCatalog.nameOf(mc.code)}',
                    style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16),
                    textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('غيّر اسم ورمز العملة كما تشاء — تطبق على كل مبالغ التطبيق',
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(ctx)),
                    textAlign: TextAlign.center),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  maxLength: 24,
                  decoration: InputDecoration(
                    labelText: 'الاسم المعروض (مثال: ريال قديم)',
                    hintText: 'اتركه فارغاً للرسمي: ${MainCurrencyCatalog.nameOf(mc.code)}',
                    counterText: '',
                    prefixIcon: const Icon(Icons.label_outline_rounded, size: 20),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: symbolCtrl,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: 'الرمز المعروض (مثال: ر.ق)',
                    hintText: 'اتركه فارغاً للرسمي',
                    counterText: '',
                    prefixIcon: const Icon(Icons.sell_outlined, size: 20),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          await WalletCurrencyPrefs.updateCustom(
                            mc.code,
                            customName: nameCtrl.text.trim(),
                            customSymbol: symbolCtrl.text.trim(),
                          );
                          await _persistDisplay(mc.code);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('حفظ التخصيص', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        await WalletCurrencyPrefs.updateCustom(mc.code, customName: '', customSymbol: '');
                        await _persistDisplay(mc.code);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) setState(() {});
                      },
                      child: const Text('إعادة للرسمي', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ================= (تفعيل) مفتاح التفعيل =================
  Future<void> _toggleActive(MainCurrency mc, bool v) async {
    // حارس: لازم تبقى عملة واحدة مفعّلة للدفع على الأقل
    if (!v && WalletCurrencyPrefs.activeCodes.length <= 1 && mc.activeForPayment) {
      toast(context, 'لازم تبقى عملة واحدة مفعّلة للدفع على الأقل — فعّل عملة أخرى أولاً', error: true);
      return;
    }
    await WalletCurrencyPrefs.setActive(mc.code, v);
    if (mounted) setState(() {});
  }

  Future<void> _removeCurrency(MainCurrency mc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إزالة العملة الرئيسية؟', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
        content: Text(
          'ستُزال «${mc.customName ?? MainCurrencyCatalog.nameOf(mc.code)}» من عملاتك الرئيسية — رصيد الجيب نفسه لا يتأثر إطلاقاً ويمكنك إضافتها مجدداً في أي وقت.',
          style: const TextStyle(fontFamily: 'A2Z', fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إزالة'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // حارس: لا تُزل آخر عملة مفعّلة للدفع
    if (mc.activeForPayment && WalletCurrencyPrefs.activeCodes.length <= 1) {
      toast(context, 'هذه آخر عملة مفعّلة للدفع — فعّل عملة أخرى أولاً ثم أزلها', error: true);
      return;
    }
    await WalletCurrencyPrefs.unassign(mc.code);
    await CurrencyPrefs.save(mc.code, name: null, symbol: null);
    if (mounted) {
      context.read<AppState>().notifyUiChanged();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = WalletCurrencyPrefs.items;
    final activeCount = WalletCurrencyPrefs.activeCodes.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('العملات الرئيسية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'إضافة عملة',
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: _openAddSheet,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'cur_add',
        onPressed: _openAddSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('أضف عملة رئيسية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        children: [
          // ============ القسم 1: تخصيص العملات الرئيسية ============
          _sectionCard(
            context: context,
            icon: Icons.tune_rounded,
            tint: const Color(0xFF059669),
            title: 'تخصيص العملات الرئيسية',
            sub: 'اختر عملات محفظتك — تخصص واحدة فقط وتترك البقية فارغة عادي، وتضيف عملات جديدة متى شئت',
            badge: '${items.length} مخصصة',
            child: items.isEmpty
                ? _emptyNote(context, 'ما خصصت أي عملة بعد — أضف عملتك الرئيسية مثل «ريال يمني قديم»')
                : Column(
                    children: [
                      for (final mc in items)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            children: [
                              Text(MainCurrencyCatalog.flagOf(mc.code), style: const TextStyle(fontSize: 22)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            mc.customName ?? MainCurrencyCatalog.nameOf(mc.code),
                                            style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (mc.customName != null || mc.customSymbol != null) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF059669).withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text('مخصصة',
                                                style: TextStyle(
                                                    fontSize: 9, fontWeight: FontWeight.w900, color: const Color(0xFF059669))),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${mc.code} • ${mc.customSymbol ?? Currencies.symbols[mc.code] ?? mc.code}${mc.customName != null ? ' — الرسمي: ${MainCurrencyCatalog.nameOf(mc.code)}' : ''}',
                                      style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'تخصيص الاسم والرمز',
                                icon: Icon(Icons.edit_outlined, size: 19, color: cs.primary),
                                onPressed: () => _openRenameSheet(mc),
                              ),
                              IconButton(
                                tooltip: 'إزالة',
                                icon: Icon(Icons.delete_outline_rounded, size: 19, color: A2Z.destructiveOf(context)),
                                onPressed: () => _removeCurrency(mc),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),

          // ============ القسم 2: تفعيل العملات الرئيسية ============
          _sectionCard(
            context: context,
            icon: Icons.toggle_on_rounded,
            tint: const Color(0xFFB45309),
            title: 'تفعيل العملات الرئيسية',
            sub: 'من عملاتك المخصصة فعّل أيها يُستخدم للدفع منه — مثال: فعّل الدولار أو السعودي فتدفع منهما مباشرة',
            badge: '$activeCount مفعّلة',
            child: items.isEmpty
                ? _emptyNote(context, 'خصص عملاتك أولاً ثم فعّل منها ما تشاء للدفع')
                : Column(
                    children: [
                      for (final mc in items)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: mc.activeForPayment
                                  ? const Color(0xFFB45309).withValues(alpha: 0.45)
                                  : cs.outlineVariant.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(MainCurrencyCatalog.flagOf(mc.code), style: const TextStyle(fontSize: 20)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(mc.customName ?? MainCurrencyCatalog.nameOf(mc.code),
                                        style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13)),
                                    Text(
                                      mc.activeForPayment ? 'مفعّلة — الدفع منها متاح في كل العمليات' : 'غير مفعّلة — لا يُدفع منها',
                                      style: TextStyle(
                                          fontFamily: 'A2Z',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: mc.activeForPayment ? const Color(0xFFB45309) : A2Z.ink3Of(context)),
                                    ),
                                  ],
                                ),
                              ),
                              // v16.20: تسمية دلالية للمفتاح — كان «switch» بلا معنى لقارئ الشاشة
                              Semantics(
                                label: 'تفعيل ${mc.code} للدفع',
                                child: Switch(
                                  value: mc.activeForPayment,
                                  activeThumbColor: const Color(0xFFB45309),
                                  onChanged: (v) => _toggleActive(mc, v),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFB45309).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 16, color: const Color(0xFFB45309)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'التفعيل مستقل عن التخصيص: التخصيص يحدد العملات الموجودة عندك، والتفعيل يحدد أيها تدفع منه — ولازم تبقى عملة واحدة مفعّلة على الأقل',
                                style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, height: 1.6, color: const Color(0xFFB45309), fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                await WalletCurrencyPrefs.resetToDefaults();
                for (final e in MainCurrencyCatalog.entries) {
                  await CurrencyPrefs.save(e.code, name: null, symbol: null);
                }
                if (mounted) {
                  context.read<AppState>().notifyUiChanged();
                  setState(() {});
                  toast(context, 'أعيدت العملات الرئيسية للوضع الافتراضي');
                }
              },
              icon: Icon(Icons.restart_alt_rounded, size: 18, color: A2Z.ink3Of(context)),
              label: Text('إعادة الافتراضي (ريال + سعودي + دولار)',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required BuildContext context,
    required IconData icon,
    required Color tint,
    required String title,
    required String sub,
    required String badge,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: tint, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                child: Text(badge,
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w900, color: tint)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(sub,
              style: TextStyle(fontFamily: 'A2Z', fontSize: 11, height: 1.6, color: A2Z.ink3Of(context))),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _emptyNote(BuildContext context, String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: A2Z.ink3Of(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, height: 1.6, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
