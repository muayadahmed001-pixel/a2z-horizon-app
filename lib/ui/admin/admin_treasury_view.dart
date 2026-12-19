// ============================================================
// A2Z HORIZON — خزينة الرسوم والمطالبات (REQ العميل 30/11)
//  1) مطالبات الإيداع: المطابقة الآلية (الاسم الرباعي + الهاتف + المبلغ)
//     ثم اعتماد بشري = آخر خطوة قبل أن يصرف السيرفر أي رصيد
//  2) طلبات الصرف: استرداد عملاء / تسوية تجار — الرصيد محجوز فوراً،
//     والتنفيذ يحوّل الصافي ويقيد الرسوم في 2107
//  3) الرسوم المعلقة (2107): لا تُحوَّل للخزينة إلا بعد مطابقة الشهادة والفحص
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/fee_summary.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';

// ---------------- أدوات قراءة آمنة من حقول الخادم ----------------
List<Map<String, dynamic>> _mapList(dynamic v) => ((v as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

String _s(dynamic v) => (v ?? '').toString();

double _num(dynamic v) => double.tryParse(_s(v).replaceAll(',', '')) ?? 0;

/// أكواد الخادم الخامة (PAYOUT_* / DEPOSIT_*) لا تظهر للمدير — رسالة عربية بديلة
String _friendly(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}

String _kindLabel(String kind) => kind == 'MERCHANT' ? 'تسوية تاجر' : 'استرداد عميل';

String _methodLabel(String? method) => _s(method).toUpperCase() == 'BANK' ? 'حساب بنكي' : 'محفظة إلكترونية';

String _acctKindLabel(String? kind) => _s(kind).toUpperCase() == 'BANK' ? 'حساب بنكي' : 'محفظة إلكترونية';

bool _isBankKind(String? kind) => _s(kind).toUpperCase() == 'BANK';

/// ورقة سبب إلزامية قبل الرفض — تُرجع null عند التراجع
Future<String?> _askReason(BuildContext context, {required String title, required String hint}) {
  return A2ZBottomSheet.show<String>(
    context: context,
    title: title,
    subtitle: 'السبب يُقيَّد في الطلب ويُرسل للطالب — لا يُنفَّذ الرفض بدونه',
    titleIcon: Icons.block_rounded,
    builder: (ctx) {
      final ctrl = TextEditingController();
      return StatefulBuilder(
        builder: (ctx, setS) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: ctrl,
              maxLines: 3,
              autofocus: true,
              onChanged: (_) => setS(() {}),
              decoration: InputDecoration(labelText: hint, filled: true, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.destructiveOf(ctx),
                minimumSize: const Size(44, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              onPressed: ctrl.text.trim().isEmpty ? null : () => Navigator.pop(ctx, ctrl.text.trim()),
              icon: const Icon(Icons.block_rounded, size: 18),
              label: const Text('متابعة الرفض', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5)),
            ),
          ],
        ),
      );
    },
  );
}

// ============================================================
// الشاشة: ثلاث تبويبات — مطالبات الإيداع / طلبات الصرف / الرسوم المعلقة
// ============================================================
class AdminTreasuryView extends StatelessWidget {
  /// التبويب الافتتاحي: 0 مطالبات الإيداع • 1 طلبات الصرف • 2 الرسوم المعلقة
  final int initialTab;
  const AdminTreasuryView({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const A2ZAppBar(title: 'خزينة الرسوم والمطالبات'),
      body: DefaultTabController(
        length: 3,
        initialIndex: _clampTab(initialTab),
        child: Column(
          children: [
            Material(
              color: cs.surface,
              child: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorWeight: 3,
                tabs: [
                  Tab(text: 'مطالبات الإيداع'),
                  Tab(text: 'طلبات الصرف'),
                  Tab(text: 'الرسوم المعلقة (2107)'),
                ],
              ),
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  _DepositClaimsTab(),
                  _PayoutRequestsTab(),
                  _FeesHoldTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static int _clampTab(int i) => i < 0 ? 0 : (i > 2 ? 2 : i);
}

// ============================================================
// عناصر مشتركة
// ============================================================

/// صندوق قاعدة/معلومة (كهرماني theme-aware)
class _InfoBox extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoBox({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final warn = A2Z.warnOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.warnSoftOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: warn.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 11.5, color: warn, height: 1.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// شريط فلاتر أفقي (رمز ← تسمية عربية)
class _ChipBar extends StatelessWidget {
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;
  const _ChipBar({required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((o) {
          final selected = o.$1 == value;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: FilterChip(
              label: Text(o.$2),
              selected: selected,
              showCheckmark: false,
              onSelected: (_) => onChanged(o.$1),
              labelStyle: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
                color: selected ? cs.onPrimary : cs.onSurfaceVariant,
              ),
              selectedColor: cs.primary,
              backgroundColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
              side: BorderSide(color: selected ? cs.primary : cs.outline.withValues(alpha: 0.5)),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// سطر مفتاح/قيمة — mono = نص لاتيني (أرقام/مراجع) مع زر نسخ
class _KV extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;
  final Color? color;
  const _KV(this.label, this.value, {this.mono = false, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final v = value.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text('$label: ', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.ink3Of(context))),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              v.isEmpty ? '—' : v,
              textDirection: mono ? TextDirection.ltr : null,
              textAlign: mono ? TextAlign.end : null,
              style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w800, color: color ?? A2Z.inkOf(context)),
            ),
          ),
          if (mono && v.isNotEmpty)
            Tooltip(
              message: 'نسخ $label',
              child: GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: v));
                  toast(context, 'نُسخ $label');
                },
                child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.copy_rounded, size: 15, color: cs.primary)),
              ),
            ),
        ],
      ),
    );
  }
}

/// صندوق ملاحظة (ملاحظة العميل / ملاحظة الإدارة / بيان الحركة)
class _NoteBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String text;
  const _NoteBox({required this.icon, required this.label, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: A2Z.ink3Of(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// الطالب: الاسم + الهاتف + شارة التوثيق
class _PersonRow extends StatelessWidget {
  final String name;
  final String phone;
  final bool kycVerified;
  const _PersonRow({required this.name, required this.phone, required this.kycVerified});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(Icons.person_outline_rounded, size: 15, color: A2Z.ink3Of(context)),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: name, style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                  if (phone.isNotEmpty) TextSpan(text: ' • $phone', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.ink3Of(context))),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          StatusChip(kycVerified ? 'موثّق' : 'غير موثّق', tone: kycVerified ? 'ok' : 'warn', small: true),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyCard({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: A2Z.ink3Of(context)),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, color: A2Z.ink3Of(context))),
        ],
      ),
    );
  }
}

/// زر قرار موحّد (هدف لمس ≥ 44dp)
Widget _decisionBtn({
  required String label,
  required IconData icon,
  required Color color,
  required VoidCallback onTap,
  bool filled = false,
}) {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(11));
  if (filled) {
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black, minimumSize: const Size(44, 46), padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6), shape: shape),
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12)),
    );
  }
  return OutlinedButton.icon(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      foregroundColor: color,
      side: BorderSide(color: color.withValues(alpha: 0.55)),
      minimumSize: const Size(44, 46),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      shape: shape,
    ),
    icon: Icon(icon, size: 16),
    label: Text(label, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12)),
  );
}

// ============================================================
// 1) مطالبات الإيداع — الاعتماد هنا فقط يصرف الرصيد
// ============================================================
class _DepositClaimsTab extends StatefulWidget {
  const _DepositClaimsTab();

  @override
  State<_DepositClaimsTab> createState() => _DepositClaimsTabState();
}

class _DepositClaimsTabState extends State<_DepositClaimsTab> with AutomaticKeepAliveClientMixin {
  String _status = 'ALL';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<Map<String, dynamic>>> _fetch() => context.read<AppState>().adminFetchDepositClaims(status: _status);

  void _reload() {
    context.read<AppState>().bump();
    setState(() => _future = _fetch());
  }

  void _setStatus(String s) => setState(() {
        _status = s;
        _future = _fetch();
      });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          const _InfoBox(icon: Icons.policy_rounded, text: 'المطابقة الآلية بالاسم الرباعي + رقم الهاتف + المبلغ؛ الإصدار يتم هنا فقط'),
          const SizedBox(height: 10),
          _ChipBar(
            options: const [('ALL', 'الكل'), ('PENDING', 'معلقة'), ('MATCHED', 'مطابقة'), ('CREDITED', 'منفذة'), ('REJECTED', 'مرفوضة')],
            value: _status,
            onChanged: _setStatus,
          ),
          if (_status == 'ALL')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '«الكل» يعرض المطالبات المعلقة والمطابقة (قيد المراجعة) — المنفذة والمرفوضة لكلٍّ منها فلتر مستقل',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
              ),
            ),
          const SizedBox(height: 10),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ جلب مطالبات الإيداع…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل مطالبات الإيداع', error: snap.error, onRetry: _reload);
              }
              final claims = snap.data ?? [];
              if (claims.isEmpty) return const _EmptyCard(icon: Icons.inbox_rounded, text: 'لا مطالبات إيداع بهذه الحالة');
              return Column(children: claims.map(_claimCard).toList());
            },
          ),
        ],
      ),
    );
  }

  Widget _claimCard(Map<String, dynamic> c) {
    final cs = Theme.of(context).colorScheme;
    final status = _s(c['status']);
    final cur = _s(c['currency']);
    final isBank = _isBankKind(c['kind']);
    final open = status == 'PENDING' || status == 'MATCHED';
    final nameOk = c['nameMatchOk'];
    // مرجع الحركة البنكية: الخادم يرسله داخل bankMatch {bankReference, narrative, valueDate} — مع قبول الحقل المسطّح احتياطاً
    final bank = c['bankMatch'] is Map ? Map<String, dynamic>.from(c['bankMatch'] as Map) : const <String, dynamic>{};
    final bankRef = _s(bank['bankReference']).isNotEmpty ? _s(bank['bankReference']) : _s(c['bankReference']);
    final narrative = _s(bank['narrative']).isNotEmpty ? _s(bank['narrative']) : _s(c['narrative']);
    final valueDate = _s(bank['valueDate']);
    final tint = isBank ? A2Z.infoOf(context) : A2Z.warnOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open ? cs.primary.withValues(alpha: 0.45) : cs.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(isBank ? Icons.account_balance_rounded : Icons.smartphone_rounded, size: 20, color: tint),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_s(c['claimNumber']), textDirection: TextDirection.ltr, textAlign: TextAlign.end, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                    Text('${_acctKindLabel(c['kind'])} • ${_s(c['providerName'])}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context))),
                    if (status == 'MATCHED')
                      Text('وُجدت حركة بنكية مطابقة — تحقق بشري قبل الإصدار', style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w800, color: cs.primary)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(feeAmt(c['amount'], cur), textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                  const SizedBox(height: 3),
                  StatusPill(status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          _PersonRow(name: _s(c['userName']), phone: _s(c['userPhone']), kycVerified: c['kycVerified'] == true),
          _KV('حساب المنصة المحوَّل إليه', '${_s(c['providerName'])} • ${_s(c['accountNumber'])}'),
          _KV('رقم العملية / السند', _s(c['operationRef']), mono: true),
          // المُحوِّل في السند + نتيجة المطابقة الآلية
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Text('المُحوِّل: ', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.ink3Of(context))),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _s(c['senderName']).isEmpty ? 'غير مذكور' : _s(c['senderName']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                  ),
                ),
                const SizedBox(width: 6),
                if (nameOk == true) ..._matchTag(Icons.verified_rounded, A2Z.okOf(context), 'الاسم مطابق')
                else if (nameOk == false) ..._matchTag(Icons.warning_amber_rounded, A2Z.warnOf(context), 'الاسم لا يطابق — تحقق يدوي')
                else ..._matchTag(Icons.hourglass_top_rounded, A2Z.ink3Of(context), 'بانتظار المطابقة الآلية'),
              ],
            ),
          ),
          if (bankRef.isNotEmpty) _KV('مرجع الحركة البنكية', valueDate.isEmpty ? bankRef : '$bankRef • ${Dates.fmtDate(valueDate)}', mono: true),
          if (narrative.isNotEmpty) _NoteBox(icon: Icons.receipt_long_rounded, label: 'بيان الحركة البنكية', text: narrative),
          if (_s(c['note']).isNotEmpty) _NoteBox(icon: Icons.notes_rounded, label: 'ملاحظة العميل', text: _s(c['note'])),
          if (_s(c['entryNumber']).isNotEmpty) _KV('رقم القيد', _s(c['entryNumber']), mono: true, color: A2Z.okOf(context)),
          if (_s(c['reviewNote']).isNotEmpty) _NoteBox(icon: Icons.rate_review_outlined, label: 'ملاحظة الإدارة', text: _s(c['reviewNote'])),
          if (open) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _decisionBtn(
                    label: 'رفض',
                    icon: Icons.close_rounded,
                    color: A2Z.destructiveOf(context),
                    onTap: () => _review(c, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _decisionBtn(
                    label: 'اعتماد وإصدار الرصيد',
                    icon: Icons.check_rounded,
                    color: A2Z.okOf(context),
                    filled: true,
                    onTap: () => _review(c, true),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _matchTag(IconData icon, Color color, String label) => [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
      ];

  Future<void> _review(Map<String, dynamic> c, bool approve) async {
    final app = context.read<AppState>();
    final amount = feeAmt(c['amount'], _s(c['currency']));
    final number = _s(c['claimNumber']);
    final who = _s(c['userName']);
    String? note;
    if (!approve) {
      note = await _askReason(context, title: 'رفض مطالبة $number', hint: 'سبب الرفض — يُبلَّغ به العميل ويُقيَّد في سجل التدقيق (إلزامي)');
      if (note == null || !mounted) return;
    }
    final okGo = await confirmMoney(
      context,
      title: approve ? 'اعتماد المطالبة وإصدار الرصيد' : 'رفض مطالبة الإيداع',
      amountLine: approve ? 'سيُقيد $amount في جيب $who — مطالبة $number' : 'ستُرفض مطالبة $number ($amount) لصالح $who ويُبلَّغ العميل بالسبب',
      sub: approve ? 'آخر خطوة بشرية قبل أن يصرف السيرفر أي رصيد — قيد حقيقي في جيب العميل' : 'لا يُقيد أي رصيد — تُغلق المطالبة بحالتها المرفوضة',
      confirmLabel: approve ? 'اعتماد وإصدار الرصيد' : 'رفض المطالبة',
      danger: !approve,
    );
    if (!okGo || !mounted) return;
    final r = await app.adminReviewDepositClaim(_s(c['id']), approve: approve, note: note);
    if (!mounted) return;
    toast(context, _friendly(r.message, r.ok ? (approve ? 'اعتُمدت المطالبة وأُصدر الرصيد' : 'رُفضت المطالبة') : 'تعذر تنفيذ القرار'), error: !r.ok);
    if (r.ok) _reload();
  }
}

// ============================================================
// 2) طلبات الصرف — استرداد عملاء / تسوية تجار
// ============================================================
class _PayoutRequestsTab extends StatefulWidget {
  const _PayoutRequestsTab();

  @override
  State<_PayoutRequestsTab> createState() => _PayoutRequestsTabState();
}

class _PayoutRequestsTabState extends State<_PayoutRequestsTab> with AutomaticKeepAliveClientMixin {
  String _kind = '';
  String _status = 'ALL';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<Map<String, dynamic>>> _fetch() => context.read<AppState>().adminFetchPayoutRequests(kind: _kind, status: _status);

  void _reload() {
    context.read<AppState>().bump();
    setState(() => _future = _fetch());
  }

  void _setFilter({String? kind, String? status}) => setState(() {
        if (kind != null) _kind = kind;
        if (status != null) _status = status;
        _future = _fetch();
      });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final labelStyle = TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context));
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          const _InfoBox(icon: Icons.lock_clock_rounded, text: 'طلب الصرف يحجز الرصيد فوراً ويبقى بانتظار موافقة بشرية — رصيد قابل للتسوية'),
          const SizedBox(height: 10),
          Text('النوع', style: labelStyle),
          const SizedBox(height: 6),
          _ChipBar(
            options: const [('', 'الكل'), ('REDEEM', 'عملاء — استرداد'), ('MERCHANT', 'تجار — تسوية')],
            value: _kind,
            onChanged: (v) => _setFilter(kind: v),
          ),
          const SizedBox(height: 8),
          Text('الحالة', style: labelStyle),
          const SizedBox(height: 6),
          _ChipBar(
            options: const [('ALL', 'الكل'), ('PENDING', 'معلقة'), ('APPROVED', 'منفذة'), ('REJECTED', 'مرفوضة')],
            value: _status,
            onChanged: (v) => _setFilter(status: v),
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ جلب طلبات الصرف…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل طلبات الصرف', error: snap.error, onRetry: _reload);
              }
              final list = snap.data ?? [];
              if (list.isEmpty) return const _EmptyCard(icon: Icons.outbox_rounded, text: 'لا طلبات صرف بهذه الحالة');
              return Column(children: list.map(_payoutCard).toList());
            },
          ),
        ],
      ),
    );
  }

  Widget _payoutCard(Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final status = _s(r['status']);
    final cur = _s(r['currency']);
    final kind = _s(r['kind']);
    final isMerchant = kind == 'MERCHANT';
    final open = status == 'PENDING';
    final merchant = _s(r['merchantName']);
    final tint = isMerchant ? A2Z.okOf(context) : A2Z.warnOf(context);
    final dest = _s(r['destinationInfo']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open ? cs.primary.withValues(alpha: 0.45) : cs.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(isMerchant ? Icons.storefront_rounded : Icons.outbox_rounded, size: 20, color: tint),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMerchant && merchant.isNotEmpty ? '${_kindLabel(kind)} — $merchant' : _kindLabel(kind),
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
                    ),
                    Text(
                      '${_s(r['requestNumber'])} • ${Dates.ago(_s(r['createdAt']))}',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(feeAmt(r['amount'], cur), textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                  const SizedBox(height: 3),
                  StatusPill(status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          _PersonRow(name: _s(r['requesterName']), phone: _s(r['requesterPhone']), kycVerified: r['kycVerified'] == true),
          const SizedBox(height: 8),
          FeeBreakdownCard(
            title: 'تفصيل المبلغ المحجوز',
            icon: Icons.receipt_long_rounded,
            lines: [
              FeeLine('المبلغ المحجوز من الجيب', feeAmt(r['amount'], cur)),
              FeeLine('رسوم المنصة → 2107', feeAmt(r['feePlatform'], cur), negative: true),
              FeeLine('الصافي المحوَّل للطالب', feeAmt(r['netAmount'], cur), emphasized: true),
            ],
          ),
          const SizedBox(height: 4),
          _KV('طريقة الصرف', dest.isEmpty ? _methodLabel(r['method']) : '${_methodLabel(r['method'])} • $dest'),
          if (_s(r['note']).isNotEmpty) _NoteBox(icon: Icons.notes_rounded, label: 'ملاحظة الطالب', text: _s(r['note'])),
          if (_s(r['entryNumber']).isNotEmpty) _KV('رقم القيد', _s(r['entryNumber']), mono: true, color: A2Z.okOf(context)),
          if (_s(r['reviewNote']).isNotEmpty) _NoteBox(icon: Icons.rate_review_outlined, label: 'ملاحظة الإدارة', text: _s(r['reviewNote'])),
          if (open) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _decisionBtn(
                    label: 'رفض وإعادة الرصيد',
                    icon: Icons.undo_rounded,
                    color: A2Z.destructiveOf(context),
                    onTap: () => _review(r, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: _decisionBtn(
                    label: 'اعتماد وتنفيذ الصرف',
                    icon: Icons.check_rounded,
                    color: A2Z.okOf(context),
                    filled: true,
                    onTap: () => _review(r, true),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _review(Map<String, dynamic> r, bool approve) async {
    final app = context.read<AppState>();
    final cur = _s(r['currency']);
    final number = _s(r['requestNumber']);
    final who = _s(r['requesterName']);
    String? note;
    if (!approve) {
      note = await _askReason(context, title: 'رفض طلب الصرف $number', hint: 'سبب الرفض — يُرسل للطالب مع إعادة رصيده المحجوز (إلزامي)');
      if (note == null || !mounted) return;
    }
    final okGo = await confirmMoney(
      context,
      title: approve ? 'اعتماد طلب الصرف وتنفيذه' : 'رفض طلب الصرف وإعادة الرصيد',
      amountLine: approve
          ? 'سيُحوَّل الصافي ${feeAmt(r['netAmount'], cur)} إلى ${_methodLabel(r['method'])} $who — الرسوم ${feeAmt(r['feePlatform'], cur)} تُقيد في 2107'
          : 'سيُرفض $number وتتحرر ${feeAmt(r['amount'], cur)} المحجوزة إلى جيب $who',
      sub: approve ? 'الرصيد محجوز — التنفيذ يحوّل الصافي ويقيد الرسوم في 2107' : 'رفض وإعادة الرصيد — يتحرر الحجز فوراً ويُخطر الطالب بالسبب',
      confirmLabel: approve ? 'اعتماد وتنفيذ الصرف' : 'رفض وإعادة الرصيد',
      danger: !approve,
    );
    if (!okGo || !mounted) return;
    final res = await app.adminReviewPayoutRequest(_s(r['id']), approve: approve, note: note);
    if (!mounted) return;
    toast(context, _friendly(res.message, res.ok ? (approve ? 'نُفذ الصرف وقُيدت الرسوم' : 'رُفض الطلب وأُعيد الرصيد') : 'تعذر تنفيذ القرار'), error: !res.ok);
    if (res.ok) _reload();
  }
}

// ============================================================
// 3) الرسوم المعلقة (2107) — أرصدة لكل عملة + تحويل إلى الخزينة
// ============================================================
class _FeesHoldTab extends StatefulWidget {
  const _FeesHoldTab();

  @override
  State<_FeesHoldTab> createState() => _FeesHoldTabState();
}

class _FeesHoldTabState extends State<_FeesHoldTab> with AutomaticKeepAliveClientMixin {
  late Future<Map<String, dynamic>> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<Map<String, dynamic>> _fetch() => context.read<AppState>().adminFetchFeesHold();

  void _reload() {
    context.read<AppState>().bump();
    setState(() => _future = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (ctx, snap) {
          final data = snap.data ?? const <String, dynamic>{};
          final account = _s(data['account']).isEmpty ? '2107' : _s(data['account']);
          final accountName = _s(data['accountName']);
          final balances = _mapList(data['balances']);
          final perCountry = _mapList(data['perCountry']);
          final loading = snap.connectionState == ConnectionState.waiting && !snap.hasData;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.account_balance_wallet_rounded, color: cs.primary, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('الحساب $account — الرسوم المعلقة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                          if (accountName.isNotEmpty)
                            Text(accountName, style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.35)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const _InfoBox(icon: Icons.hourglass_bottom_rounded, text: 'رسوم المنصة والتشغيل والتوثيق وفروق تبديل العملات تُحبس هنا ولا تُحوَّل للخزينة إلا بعد مطابقة الشهادة والفحص'),
              const SizedBox(height: 14),
              if (loading)
                const LoadingView(label: 'جارٍ جلب الرسوم المعلقة…')
              else if (snap.hasError)
                ErrorRetryCard(label: 'تعذر تحميل الرسوم المعلقة', error: snap.error, onRetry: _reload)
              else ...[
                if (balances.isEmpty)
                  const _EmptyCard(icon: Icons.savings_outlined, text: 'لا رسوم معلقة حالياً — الحساب صفر في كل العملات')
                else
                  ...balances.map((b) => _balanceCard(b, perCountry.where((x) => _s(x['currency']) == _s(b['currency'])).toList())),
                const SizedBox(height: 14),
                _ReleaseFeesForm(balances: balances, account: account, onDone: _reload),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _balanceCard(Map<String, dynamic> b, List<Map<String, dynamic>> countries) {
    final cs = Theme.of(context).colorScheme;
    final cur = _s(b['currency']);
    final name = Currencies.nameOf(cur);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.savings_rounded, size: 20, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cur + (name.isEmpty ? '' : ' — $name'),
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
                ),
              ),
              Text(feeAmt(b['balance'], cur), textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: cs.primary)),
            ],
          ),
          if (countries.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('المعلق حسب الدولة', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
            ...countries.map(
              (c) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Text('• ${_s(c['countryCode'])}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkSoftOf(context))),
                    const Spacer(),
                    Text(feeAmt(c['balance'], cur), textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// نموذج التحويل: عملة + مبلغ + ملاحظة → adminReleaseFees بعد تأكيد مالي
class _ReleaseFeesForm extends StatefulWidget {
  final List<Map<String, dynamic>> balances;
  final String account;
  final VoidCallback onDone;
  const _ReleaseFeesForm({required this.balances, required this.account, required this.onDone});

  @override
  State<_ReleaseFeesForm> createState() => _ReleaseFeesFormState();
}

class _ReleaseFeesFormState extends State<_ReleaseFeesForm> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late String _currency;
  bool _busy = false;

  /// العملات ذات رصيد معلق > 0 — لا معنى لتحويل عملة رصيدها صفر
  List<Map<String, dynamic>> get _available => widget.balances.where((b) => _num(b['balance']) > 0).toList();

  double get _balance => _available.where((b) => _s(b['currency']) == _currency).map((b) => _num(b['balance'])).firstOrNull ?? 0;

  @override
  void initState() {
    super.initState();
    final list = _available;
    _currency = list.isNotEmpty ? _s(list.first['currency']) : 'YER';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _amountCtrl.text.trim().replaceAll(',', '');
    final amt = double.tryParse(raw);
    if (amt == null || amt <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً أكبر من صفر', error: true);
      return;
    }
    if (!Money.allowsDecimals(_currency) && raw.contains('.')) {
      toast(context, '${Currencies.nameOf(_currency)} يُحوَّل بأرقام صحيحة بلا كسور', error: true);
      return;
    }
    final bal = _balance;
    if (amt > bal) {
      toast(context, 'المبلغ يتجاوز الرسوم المعلقة (${feeAmt(bal, _currency)})', error: true);
      return;
    }
    final note = _noteCtrl.text.trim();
    final ok = await confirmMoney(
      context,
      title: 'تحويل رسوم معلقة إلى الخزينة',
      amountLine: '${feeAmt(raw, _currency)} من حساب ${widget.account} (${_s(_currency)}) إلى الحساب التشغيلي (1201)',
      sub: 'تحويل من حساب الأمانة إلى الحساب التشغيلي بنفس البنك — بعد المطابقة والفحص فقط',
      confirmLabel: 'تحويل إلى الخزينة',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final r = await context.read<AppState>().adminReleaseFees(currency: _currency, amount: raw, note: note.isEmpty ? null : note);
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, _friendly(r.message, r.ok ? 'حُوّلت الرسوم إلى الخزينة' : 'تعذر التحويل'), error: !r.ok);
    if (r.ok) {
      _amountCtrl.clear();
      _noteCtrl.clear();
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = _available;
    if (list.isEmpty) {
      return const _EmptyCard(icon: Icons.task_alt_rounded, text: 'لا رسوم معلقة قابلة للتحويل حالياً — سيظهر النموذج فور تراكم رسوم بأي عملة');
    }
    if (!list.any((b) => _s(b['currency']) == _currency)) _currency = _s(list.first['currency']);
    final name = Currencies.nameOf(_currency);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_horiz_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text('تحويل رسوم معلقة إلى الخزينة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
            ],
          ),
          const SizedBox(height: 4),
          Text('DR ${widget.account} / CR 1201 — بلا حركة بنكية: من حساب الأمانة إلى الحساب التشغيلي في نفس البنك', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('fees-release-cur-$_currency'),
                  initialValue: _currency,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'العملة', filled: true, border: OutlineInputBorder()),
                  items: list
                      .map((b) => DropdownMenuItem(
                            value: _s(b['currency']),
                            child: Text('${_s(b['currency'])} — ${feeAmt(b['balance'], _s(b['currency']))}', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5)),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v ?? _currency),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.end,
                  decoration: InputDecoration(
                    labelText: 'المبلغ',
                    helperText: 'المعلق: ${feeAmt(_balance, _currency)}',
                    helperMaxLines: 1,
                    filled: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'ملاحظة (اختياري) — مرجع المطابقة أو الشهادة', filled: true, border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.okOf(context),
                minimumSize: const Size(44, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              onPressed: _busy ? null : _submit,
              icon: Icon(_busy ? Icons.hourglass_top_rounded : Icons.volunteer_activism_rounded, size: 18),
              label: Text(_busy ? 'جارٍ تحويل الرسوم…' : 'تحويل $name إلى الخزينة', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5)),
            ),
          ),
        ],
      ),
    );
  }
}
