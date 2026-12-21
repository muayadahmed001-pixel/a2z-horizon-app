// ============================================================
// A2Z HORIZON — حسابات الوكيل لاستلام تحويلات العملاء (REQ صاحب التطبيق 30/11)
// «هنا مفروض يطلع اسم الوكيل ورصيده القابل للتغذية وتحته حساباته البنكية والمحافظ»
//   • AgentAccountsMiniList: صفوف الحسابات (بنك/محفظة) أسفل الأرصدة — المزوّد،
//     رقم الحساب/IBAN/رقم المحفظة، العملة، وحالة التفعيل + زر «إضافة/تعديل الحسابات»
//   • AgentAccountsLive: نفس القائمة مع جلب تلقائي (لملخص الرئيسية)
//   • showAgentAccountsSheet: ورقة إضافة/تعديل/تعطيل الحسابات — اسم صاحب الحساب
//     مقفل على الاسم المسجل (الاسم الرباعي) → saveAgentMyAccount
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/premium.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import '../customer/funding_hub.dart';

bool _acctActive(Map<String, dynamic> a) => a['active'] != false;

bool _acctIsBank(Map<String, dynamic> a) => (a['kind'] ?? 'BANK').toString().toUpperCase() != 'EWALLET';

String _acctNumber(Map<String, dynamic> a) {
  if (_acctIsBank(a)) {
    final n = (a['accountNumber'] ?? '').toString();
    return n.isNotEmpty ? n : (a['iban'] ?? '').toString();
  }
  return (a['walletNumber'] ?? '').toString();
}

Color _kindTint(bool bank, BuildContext context) => bank ? A2Z.infoOf(context) : A2Z.warnOf(context);

String _kindLabel(bool bank) => bank ? 'حساب بنكي' : 'محفظة إلكترونية';

String _acctKindLabel(Map<String, dynamic> a) => _kindLabel(_acctIsBank(a));

/// رسالة ودّية: الرسائل الخام الخادمية (ALL_CAPS) تُستبدل بنص مفهوم
String _friendly(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}

// ============================================================
// قائمة الحسابات المصغّرة — داخل بطاقة المحفظة / ملخص الرئيسية
// ============================================================
class AgentAccountsMiniList extends StatelessWidget {
  final List<Map<String, dynamic>> accounts;
  final VoidCallback? onManage;

  /// الرئيسية: صفّان كحد أقصى ثم «+N حسابات أخرى»
  final bool compact;

  /// خطأ جلب (يظهر بدل تلميح الفراغ عند غياب البيانات)
  final String? errorText;
  const AgentAccountsMiniList({super.key, required this.accounts, this.onManage, this.compact = false, this.errorText});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visible = compact && accounts.length > 2 ? accounts.take(2).toList() : accounts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.swap_horiz_rounded, size: 15, color: cs.onSurfaceVariant),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'حساباتي لاستلام تحويلات العملاء',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (accounts.isEmpty)
          _HintRow(
            icon: errorText == null ? Icons.info_outline_rounded : Icons.cloud_off_rounded,
            text: errorText ??
                'لا حسابات بعد — أضف حساباً بنكياً أو محفظة باسمك ليحوّل إليك عملاؤك عند طلب التغذية',
          )
        else ...[
          for (final a in visible) _AccountRow(account: a, compact: compact),
          if (compact && accounts.length > 2)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Text(
                '+${accounts.length - 2} حسابات أخرى — من المحفظة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w800),
              ),
            ),
        ],
        if (onManage != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onManage,
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.primary,
              side: BorderSide(color: cs.primary.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 9),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.add_card_rounded, size: 17),
            label: const Text('إضافة/تعديل الحسابات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
          ),
        ],
      ],
    );
  }
}

/// سطر تلميح خفيف داخل البطاقة
class _HintRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _HintRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// صف حساب واحد: أيقونة النوع + المزوّد + رقم الحساب/المحفظة + العملة + حالة التفعيل
class _AccountRow extends StatelessWidget {
  final Map<String, dynamic> account;
  final bool compact;
  const _AccountRow({required this.account, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bank = _acctIsBank(account);
    final active = _acctActive(account);
    final tint = _kindTint(bank, context);
    final cur = (account['currency'] ?? '').toString();
    final curName = Currencies.nameOf(cur);
    final number = _acctNumber(account);
    return Opacity(
      opacity: active ? 1 : 0.62,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outline.withValues(alpha: 0.55)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                bank ? Icons.account_balance_rounded : Icons.smartphone_rounded,
                color: tint,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${account['providerName'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: cs.onSurface),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    compact ? '${_acctKindLabel(account)} • $curName' : '${_acctKindLabel(account)} • $curName (${Currencies.symbolOf(cur)})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    alignment: AlignmentDirectional.centerEnd,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      number.isEmpty ? '—' : number,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: cs.onSurface),
                    ),
                  ),
                  const SizedBox(height: 3),
                  ActiveChip(active: active),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شارة حالة الحساب: مفعّل / معطّل
class ActiveChip extends StatelessWidget {
  final bool active;
  final bool small;
  const ActiveChip({super.key, required this.active, this.small = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = active
        ? A2Z.okOf(context)
        : cs.onSurfaceVariant;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        active ? 'مفعّل' : 'معطّل',
        style: TextStyle(fontSize: small ? 9.5 : 10, fontWeight: FontWeight.w900, color: color),
      ),
    );
  }
}

/// القائمة مع الجلب التلقائي — تُستخدم في ملخص الرئيسية
class AgentAccountsLive extends StatelessWidget {
  final VoidCallback? onManage;
  final bool compact;
  const AgentAccountsLive({super.key, this.onManage, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: app.fetchAgentMyAccounts(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Column(
            children: [
              SkeletonBox(height: 52, radius: 12),
              SizedBox(height: 6),
              SkeletonBox(height: 52, radius: 12),
            ],
          );
        }
        final list = snap.data ?? const <Map<String, dynamic>>[];
        return AgentAccountsMiniList(
          accounts: list,
          compact: compact,
          onManage: onManage,
          errorText: snap.hasError && list.isEmpty ? 'تعذر جلب حساباتك — اسحب للتحديث أو أعد المحاولة' : null,
        );
      },
    );
  }
}

// ============================================================
// الورقة: إضافة / تعديل / تعطيل الحسابات
// ============================================================
void showAgentAccountsSheet(
  BuildContext context, {
  List<Map<String, dynamic>>? initialAccounts,
  VoidCallback? onChanged,
}) {
  A2ZBottomSheet.show(
    context: context,
    title: 'حساباتي لاستلام تحويلات العملاء',
    subtitle: 'حساباتك البنكية والمحافظ التي يحوّل إليها عملاؤك — الاسم مقفل على اسمك المسجل',
    titleIcon: Icons.credit_card_rounded,
    builder: (_) => _AgentAccountsSheet(initial: initialAccounts, onChanged: onChanged),
  );
}

class _AgentAccountsSheet extends StatefulWidget {
  final List<Map<String, dynamic>>? initial;
  final VoidCallback? onChanged;
  const _AgentAccountsSheet({this.initial, this.onChanged});

  @override
  State<_AgentAccountsSheet> createState() => _AgentAccountsSheetState();
}

class _AgentAccountsSheetState extends State<_AgentAccountsSheet> {
  List<Map<String, dynamic>> _accounts = const [];
  bool _loading = false;
  bool _saving = false;
  String? _loadError;

  final _providerCtrl = TextEditingController();
  final _holderCtrl = TextEditingController();
  final _accountNoCtrl = TextEditingController();
  final _ibanCtrl = TextEditingController();
  final _walletNoCtrl = TextEditingController();
  String _kind = 'BANK';
  String _currency = 'YER';
  String? _editingId;
  bool _editingActive = true;
  final Map<String, String> _errors = {};

  final _listKey = GlobalKey();
  final _formKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null && init.isNotEmpty) {
      _accounts = init;
    } else {
      _loading = true;
      _load();
    }
    // اسم صاحب الحساب مقفل على الاسم المسجل الرباعي
    _holderCtrl.text = context.read<AppState>().me?.name ?? '';
  }

  @override
  void dispose() {
    _providerCtrl.dispose();
    _holderCtrl.dispose();
    _accountNoCtrl.dispose();
    _ibanCtrl.dispose();
    _walletNoCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await context.read<AppState>().fetchAgentMyAccounts();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _accounts = list;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'تعذر جلب حساباتك — تحقق من الاتصال ثم أعد المحاولة.';
      });
    }
  }

  void _scrollTo(GlobalKey key, double alignment) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 280), curve: Curves.easeOut, alignment: alignment);
      }
    });
  }

  /// تعبئة النموذج من حساب موجود (تعديل) ثم التمرير إلى النموذج
  void _pick(Map<String, dynamic> a) {
    setState(() {
      _editingId = a['id']?.toString();
      _kind = _acctIsBank(a) ? 'BANK' : 'EWALLET';
      _providerCtrl.text = (a['providerName'] ?? '').toString();
      _accountNoCtrl.text = (a['accountNumber'] ?? '').toString();
      _ibanCtrl.text = (a['iban'] ?? '').toString();
      _walletNoCtrl.text = (a['walletNumber'] ?? '').toString();
      _currency = Currencies.all.contains(a['currency']) ? a['currency'].toString() : 'YER';
      _editingActive = _acctActive(a);
      _errors.clear();
    });
    _scrollTo(_formKey, 0.08);
  }

  void _resetForm() {
    setState(() {
      _editingId = null;
      _kind = 'BANK';
      _currency = 'YER';
      _editingActive = true;
      _providerCtrl.clear();
      _accountNoCtrl.clear();
      _ibanCtrl.clear();
      _walletNoCtrl.clear();
      _errors.clear();
    });
  }

  Future<void> _toggle(Map<String, dynamic> a) async {
    if (_saving) return;
    final next = !_acctActive(a);
    setState(() => _saving = true);
    final payload = Map<String, dynamic>.from(a)
      ..['id'] = a['id']
      ..['active'] = next;
    final r = await context.read<AppState>().saveAgentMyAccount(payload);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok && _editingId != null && _editingId == a['id']?.toString()) _editingActive = next;
    });
    toast(
      context,
      _friendly(r.message, r.ok ? (next ? 'تفعيل الحساب' : 'تعطيل الحساب') : 'تعذر الحفظ — تحقق من الاتصال'),
      error: !r.ok,
    );
    if (r.ok) {
      HapticFeedback.lightImpact();
      widget.onChanged?.call();
      await _load();
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final errors = <String, String>{};
    final provider = _providerCtrl.text.trim();
    final holder = _holderCtrl.text.trim();
    final accountNo = _accountNoCtrl.text.trim();
    final iban = _ibanCtrl.text.trim();
    final walletNo = _walletNoCtrl.text.trim();
    final isBank = _kind == 'BANK';
    if (provider.isEmpty) errors['provider'] = 'أدخل اسم البنب أو شركة المحفظة';
    if (holder.isEmpty) errors['holder'] = 'اسمك المسجل غير متوفر — أعد تسجيل الدخول';
    if (isBank && accountNo.isEmpty) errors['accountNumber'] = 'أدخل رقم الحساب البنكي';
    if (!isBank && walletNo.isEmpty) errors['walletNumber'] = 'أدخل رقم المحفظة المربوط باسمك';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      toast(context, errors.values.first, error: true);
      return;
    }
    setState(() => _saving = true);
    final payload = <String, dynamic>{
      if (_editingId != null) 'id': _editingId,
      'kind': _kind,
      'providerName': provider,
      'holderName': holder,
      'accountNumber': accountNo,
      if (isBank) 'iban': iban,
      if (!isBank) 'walletNumber': walletNo,
      'currency': _currency,
      if (_editingId != null) 'active': _editingActive,
    };
    final r = await context.read<AppState>().saveAgentMyAccount(payload);
    if (!mounted) return;
    setState(() => _saving = false);
    toast(
      context,
      _friendly(
        r.message,
        r.ok
            ? (_editingId == null ? 'أُضيف الحساب — يظهر لعملائك في صفحة التغذية' : 'حُفظ تعديل الحساب')
            : 'تعذر الحفظ — تحقق من الاتصال',
      ),
      error: !r.ok,
    );
    if (r.ok) {
      HapticFeedback.mediumImpact();
      _resetForm();
      widget.onChanged?.call();
      await _load();
      _scrollTo(_listKey, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isBank = _kind == 'BANK';
    final editing = _editingId != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HubInfoLine(
          icon: Icons.lock_person_rounded,
          text: 'اسم صاحب الحساب مقفل على اسمك المسجل (الاسم الرباعي) — يجب أن يطابق اسم المُحوِّل في السند. الحسابات المفعّلة تظهر لعملائك عند طلب التغذية.',
        ),
        const SizedBox(height: 4),

        // ============ الحسابات الحالية ============
        HubSectionHeader('حساباتي الحالية', key: _listKey),
        if (_loading && _accounts.isEmpty)
          const Column(
            children: [
              SkeletonBox(height: 70, radius: 12),
              SizedBox(height: 8),
              SkeletonBox(height: 70, radius: 12),
            ],
          )
        else if (_loadError != null && _accounts.isEmpty)
          PremiumAlert(
            type: PremiumAlertType.danger,
            title: 'تعذر جلب حساباتك',
            message: _loadError,
            action: TextButton(
              onPressed: _load,
              child: const Text('إعادة المحاولة', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          )
        else if (_accounts.isEmpty)
          const _HintRow(
            icon: Icons.info_outline_rounded,
            text: 'لا حسابات بعد — أضف حساباً بنكياً أو محفظة من النموذج أسفله ليحوّل إليك عملاؤك.',
          )
        else
          for (final a in _accounts) _ManageAccountRow(account: a, saving: _saving, onEdit: () => _pick(a), onToggle: () => _toggle(a)),

        const SizedBox(height: 16),

        // ============ النموذج ============
        HubSectionHeader(editing ? 'تعديل الحساب' : 'إضافة حساب جديد', key: _formKey),
        const SizedBox(height: 8),
        // نوع الحساب — v16.45 QA: شريحتا اختيار أفقيتان → قائمة منسدلة واحدة
        DropdownButtonFormField<String>(
          key: ValueKey('acct-kind-$_kind'),
          initialValue: _kind,
          isExpanded: true,
          borderRadius: BorderRadius.circular(14),
          decoration: InputDecoration(
            labelText: 'نوع الحساب',
            prefixIcon: const Icon(Icons.category_rounded, size: 18),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          items: [
            DropdownMenuItem(
              value: 'BANK',
              child: Row(children: [
                const Icon(Icons.account_balance_rounded, size: 17),
                const SizedBox(width: 8),
                Expanded(child: Text('بنك')),
              ]),
            ),
            DropdownMenuItem(
              value: 'EWALLET',
              child: Row(children: [
                const Icon(Icons.smartphone_rounded, size: 17),
                const SizedBox(width: 8),
                Expanded(child: Text('محفظة إلكترونية')),
              ]),
            ),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _kind = v);
          },
        ),
        const SizedBox(height: 10),
        _AcctField(
          controller: _providerCtrl,
          label: isBank ? 'اسم البنك' : 'شركة المحفظة',
          icon: Icons.account_balance_outlined,
          numeric: false,
          errorText: _errors['provider'],
        ),
        const SizedBox(height: 8),
        // اسم صاحب الحساب — مقفل (يطابق الاسم المسجل الرباعي)
        TextField(
          controller: _holderCtrl,
          readOnly: true,
          decoration: InputDecoration(
            labelText: 'اسم صاحب الحساب',
            prefixIcon: const Icon(Icons.badge_outlined, size: 20),
            suffixIcon: Icon(Icons.lock_rounded, size: 18, color: cs.onSurfaceVariant),
            helperText: 'يجب أن يطابق اسمك المسجل — الاسم الرباعي',
            helperMaxLines: 2,
            errorText: _errors['holder'],
            errorMaxLines: 2,
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
          ),
        ),
        const SizedBox(height: 8),
        if (isBank) ...[
          _AcctField(
            controller: _accountNoCtrl,
            label: 'رقم الحساب',
            icon: Icons.numbers_rounded,
            errorText: _errors['accountNumber'],
          ),
          const SizedBox(height: 8),
          _AcctField(
            controller: _ibanCtrl,
            label: 'IBAN (اختياري)',
            icon: Icons.credit_card_rounded,
            helperText: 'الآيبان الكامل إن وُجد — يظهر للعميل ليعتمد عليه في السند',
          ),
        ] else
          _AcctField(
            controller: _walletNoCtrl,
            label: 'رقم المحفظة',
            icon: Icons.wallet_rounded,
            helperText: 'رقم المحفظة المربوط باسمك أنت — يظهر للعميل ليتحوّل إليه',
            errorText: _errors['walletNumber'],
          ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _currency,
          decoration: InputDecoration(
            labelText: 'عملة الحساب',
            prefixIcon: const Icon(Icons.currency_exchange_rounded, size: 20),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
          ),
          items: Currencies.all
              .map((c) => DropdownMenuItem(value: c, child: Text('${Currencies.nameOf(c)} ($c)', style: const TextStyle(fontSize: 12.5))))
              .toList(),
          onChanged: (v) => setState(() => _currency = v ?? 'YER'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (editing) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : _resetForm,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('إلغاء التعديل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              flex: 2,
              child: PremiumGradientButton(
                label: editing ? 'حفظ التعديل' : 'إضافة الحساب',
                icon: Icons.save_rounded,
                busy: _saving,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// صف حساب داخل الورقة: بيانات الحساب + تعديل + تعطيل/تفعيل
class _ManageAccountRow extends StatelessWidget {
  final Map<String, dynamic> account;
  final bool saving;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  const _ManageAccountRow({required this.account, required this.saving, required this.onEdit, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bank = _acctIsBank(account);
    final active = _acctActive(account);
    final tint = _kindTint(bank, context);
    final cur = (account['currency'] ?? '').toString();
    final curName = Currencies.nameOf(cur);
    final number = _acctNumber(account);
    final toggleColor = active
        ? A2Z.destructiveOf(context)
        : A2Z.okOf(context);
    return Opacity(
      opacity: active ? 1 : 0.7,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cs.outline.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    bank ? Icons.account_balance_rounded : Icons.smartphone_rounded,
                    color: tint,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${account['providerName'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: cs.onSurface),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_acctKindLabel(account)} • $curName (${Currencies.symbolOf(cur)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        number.isEmpty ? '—' : number,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: cs.onSurface),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ActiveChip(active: active),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: saving ? null : onEdit,
                  style: TextButton.styleFrom(
                    foregroundColor: cs.primary,
                    // هدف لمس 44dp (كان VisualDensity.compact ≈ 32dp)
                    minimumSize: const Size(64, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: const Text('تعديل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: saving ? null : onToggle,
                  style: TextButton.styleFrom(
                    foregroundColor: toggleColor,
                    minimumSize: const Size(64, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  icon: Icon(active ? Icons.block_rounded : Icons.check_circle_outline_rounded, size: 15),
                  label: Text(
                    active ? 'تعطيل' : 'تفعيل',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// حقل نصي موحّد داخل الورقة — أرقام الحسابات باتجاه LTR والأسما باتجاه السياق
class _AcctField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool numeric;
  final String? helperText;
  final String? errorText;
  const _AcctField({
    required this.controller,
    required this.label,
    required this.icon,
    this.numeric = true,
    this.helperText,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textDirection: numeric ? TextDirection.ltr : null,
      autocorrect: false,
      keyboardType: TextInputType.text,
      style: numeric
          ? const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5)
          : const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        helperText: helperText,
        helperMaxLines: 2,
        errorText: errorText,
        errorMaxLines: 2,
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
      ),
    );
  }
}
