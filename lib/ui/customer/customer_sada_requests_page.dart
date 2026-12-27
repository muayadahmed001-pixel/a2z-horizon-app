// ============================================================
// A2Z HORIZON — طلب سداد / جمع أموال (v16.9)
// الخدمة: مطالبة فردية (سدّد لي) وجماعية (جمعية/حدث بمشاركين) —
// نمط جوالي ومحفظتي من ناتج الهندسة العكسية للمحافظ اليمنية.
// ثلاث مراحل: إنشاء الطلب ← متابعة الحالات ← سداد/رفض/إلغاء.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

class CustomerSadaRequestsPage extends StatefulWidget {
  const CustomerSadaRequestsPage({super.key});

  @override
  State<CustomerSadaRequestsPage> createState() => _CustomerSadaRequestsPageState();
}

class _CustomerSadaRequestsPageState extends State<CustomerSadaRequestsPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  int _tab = 0; // 0 واردة (عليّ) / 1 صادرة (طلباتي)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final lists = await app.wx.sadaLists(app.me!.id);
      if (!mounted) return;
      setState(() {
        _incoming = lists.incoming;
        _outgoing = lists.outgoing;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
      backgroundColor: ok ? A2Z.ok : A2Z.destructive,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _createRequest() async {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final phonesCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    bool group = false;
    final ok = await showModalBottomSheet<bool>(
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
                  Text('طلب سداد جديد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(ctx))),
                  const SizedBox(height: 4),
                  Text('مطالبة فردية أو مطالبة جماعية لعدة أرقام (جمعية، حدث، مساهمة)', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx))),
                  const SizedBox(height: 14),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, icon: Icon(Icons.person_rounded, size: 16), label: Text('فردي')),
                      ButtonSegment(value: true, icon: Icon(Icons.groups_rounded, size: 16), label: Text('جماعي')),
                    ],
                    selected: {group},
                    onSelectionChanged: (s) => setSheet(() => group = s.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(labelText: 'العنوان (مثال: مساهمة عزاء / جمعية رمضان)', border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                    decoration: InputDecoration(labelText: 'المبلغ لكل شخص (ر.ي)', border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phonesCtrl,
                    keyboardType: TextInputType.phone,
                    maxLines: group ? 3 : 1,
                    decoration: InputDecoration(
                      labelText: group ? 'الأرقام مفصولة بفواصل (77xxxxxxx, 73xxxxxxx)' : 'رقم المستلم (77xxxxxxxx)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: 'ملاحظة (اختياري)', border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: const Text('إرسال الطلبات', style: TextStyle(fontWeight: FontWeight.w600)),
                      onPressed: () {
                        final amount = Money.parse(amountCtrl.text);
                        if (titleCtrl.text.trim().isEmpty) {
                          Navigator.pop(ctx);
                          _toast('اكتب عنوان الطلب', ok: false);
                          return;
                        }
                        if (amount <= 0) {
                          Navigator.pop(ctx);
                          _toast('المبلغ غير صالح', ok: false);
                          return;
                        }
                        Navigator.pop(ctx, true);
                        _submit(titleCtrl.text, amount, phonesCtrl.text, noteCtrl.text, group);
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
    if (ok != true) return;
  }

  Future<void> _submit(String title, int amount, String phonesRaw, String note, bool group) async {
    final app = context.read<AppState>();
    final phones = phonesRaw.split(RegExp(r'[,\n،]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final res = await app.wx.sadaCreate(
      creatorId: app.me!.id,
      title: title,
      amountPerMember: amount,
      currency: 'YER',
      kind: group ? 'GROUP' : 'SINGLE',
      memberPhones: phones,
      note: note,
    );
    _toast(res.message, ok: res.ok);
    if (res.ok) await _load();
  }

  Future<void> _pay(Map<String, dynamic> item) async {
    final app = context.read<AppState>();
    final req = item['request'] as SadaRequest;
    final res = await app.wx.sadaPay(userId: app.me!.id, requestId: req.id);
    _toast(res.message, ok: res.ok);
    if (res.ok) await _load();
  }

  Future<void> _decline(Map<String, dynamic> item) async {
    final app = context.read<AppState>();
    final req = item['request'] as SadaRequest;
    final res = await app.wx.sadaDecline(userId: app.me!.id, requestId: req.id);
    _toast(res.message, ok: res.ok);
    await _load();
  }

  Future<void> _cancel(Map<String, dynamic> item) async {
    final app = context.read<AppState>();
    final req = item['request'] as SadaRequest;
    final res = await app.wx.sadaCancel(creatorId: app.me!.id, requestId: req.id);
    _toast(res.message, ok: res.ok);
    await _load();
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'OPEN':
        return 'بانتظار السداد';
      case 'PAID':
        return 'مسدد كاملاً';
      case 'CANCELLED':
        return 'ملغى';
      case 'PENDING':
        return 'لم يسدد بعد';
      case 'DECLINED':
        return 'مرفوض';
      default:
        return s;
    }
  }

  Color _statusColor(BuildContext c, String s) {
    switch (s) {
      case 'OPEN':
      case 'PENDING':
        return A2Z.warnOf(c);
      case 'PAID':
        return A2Z.okOf(c);
      default:
        return A2Z.mutedOf(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = _tab == 0 ? _incoming : _outgoing;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.request_quote_rounded,
                title: 'طلب سداد وجمع أموال',
                sub: 'مطالبة فردية أو جماعية — نمط جوالي ومحفظتي',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('الواردة عليّ'), icon: Icon(Icons.download_rounded, size: 16)),
                  ButtonSegment(value: 1, label: Text('طلباتي'), icon: Icon(Icons.manage_accounts_rounded, size: 16)),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
            ),
            Expanded(
              child: _loading
                  // v16.46.3: هيكل قائمة بدل الدوار (بطاقات المطالبات معروفة الشكل)
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                      child: A2ZSkeletonList(count: 3),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                            label: const Text('إنشاء طلب سداد', style: TextStyle(fontWeight: FontWeight.w600)),
                            onPressed: _createRequest,
                          ),
                          const SizedBox(height: 12),
                          if (items.isEmpty)
                            EmptyState(
                              icon: Icons.request_quote_outlined,
                              title: _tab == 0 ? 'لا مطالبات عليك' : 'لم تُنشئ طلبات بعد',
                              sub: _tab == 0
                                  ? 'عندما يطلب منك أحد سداداً سيظهر هنا'
                                  : 'أنشئ مطالبة فردية أو جماعية واجمع أموالك بسهولة',
                            )
                          else
                            ...items.map((item) => _buildCard(context, item)),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, Map<String, dynamic> item) {
    final cs = Theme.of(context).colorScheme;
    if (_tab == 0) {
      final member = item['member'] as SadaMember;
      final req = item['request'] as SadaRequest;
      final creatorName = (item['creatorName'] ?? '') as String;
      final paid = member.status == 'PAID';
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(paid ? Icons.check_circle_rounded : Icons.pending_rounded, size: 18, color: _statusColor(context, member.status)),
                const SizedBox(width: 8),
                Expanded(child: Text(req.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text(Money.fmt(member.amount, withSymbol: true, cur: req.currency), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: cs.primary)),
              ],
            ),
            const SizedBox(height: 4),
            Text('من «$creatorName» — ${_statusLabel(member.status)}', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            if (req.note != null && req.note!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(req.note!, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
              ),
            if (!paid && member.status != 'DECLINED') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.payments_rounded, size: 16),
                      label: const Text('سدد الآن', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      onPressed: () => _pay(item),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _decline(item),
                    child: Text('رفض', style: TextStyle(fontSize: 12.5, color: A2Z.destructiveOf(context), fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    }
    // طلباتي (منشئ)
    final req = item['request'] as SadaRequest;
    final membersTotal = (item['membersTotal'] as int?) ?? 0;
    final paidCount = (item['paidCount'] as int?) ?? 0;
    final paidTotal = (item['paidTotal'] as int?) ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(req.kind == 'GROUP' ? Icons.groups_rounded : Icons.person_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(req.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(_statusLabel(req.status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _statusColor(context, req.status))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _miniStat(context, 'المستلمون', '$membersTotal'),
              const SizedBox(width: 8),
              _miniStat(context, 'سددوا', '$paidCount'),
              const SizedBox(width: 8),
              Expanded(child: _miniStat(context, 'المجموع الواصل', Money.fmt(paidTotal, withSymbol: true, cur: req.currency))),
            ],
          ),
          const SizedBox(height: 8),
          ...((item['members'] as List?)?.cast<SadaMember>() ?? []).map((m) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(
                      m.status == 'PAID' ? Icons.check_circle_outline_rounded : (m.status == 'DECLINED' ? Icons.cancel_outlined : Icons.hourglass_top_rounded),
                      size: 15,
                      color: m.status == 'PAID' ? A2Z.okOf(context) : (m.status == 'DECLINED' ? A2Z.destructiveOf(context) : A2Z.mutedOf(context)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(m.phone, style: TextStyle(fontSize: 12, color: A2Z.inkOf(context)))),
                    Text(_statusLabel(m.status), style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                  ],
                ),
              )),
          if (req.status == 'OPEN') ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                icon: Icon(Icons.close_rounded, size: 16, color: A2Z.destructiveOf(context)),
                label: Text('إلغاء الطلب', style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 12, fontWeight: FontWeight.w700)),
                onPressed: () => _cancel(item),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniStat(BuildContext context, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
        ],
      ),
    );
  }
}
