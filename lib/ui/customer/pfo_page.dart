// ============================================================
// A2Z HORIZON — الدفع عن الآخرين (REQ العميل 2/12)
// «الدفع عن الآخرين: تحديد السقف المسموح وإضافة الأشخاص المسموح
// لهم بطلب الدفع» — أضيف الأشخاص وأحدد لكل شخص سقفاً لكل طلب
// وسقفاً يومياً، وهو يستطيع إرسال طلب دفع عنك توافق عليه وتدفع.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'customer_ops.dart' show PocketPicker;

class PayForOthersPage extends StatefulWidget {
  const PayForOthersPage({super.key});

  @override
  State<PayForOthersPage> createState() => _PayForOthersPageState();
}

class _PayForOthersPageState extends State<PayForOthersPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<PfoAllowee> _allowees = [];
  List<PfoRequest> _incoming = [];
  List<PfoRequest> _mine = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final allowees = await app.fin.pfoMyAllowees(app.me!.id);
      final incoming = await app.fin.pfoIncomingRequests(app.me!.id);
      final mine = await app.fin.pfoMyRequests(app.me!.id);
      if (!mounted) return;
      setState(() {
        _allowees = allowees;
        _incoming = incoming;
        _mine = mine;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _userNameById(int id) async {
    try {
      final app = context.read<AppState>();
      final u = await app.repo.user(id);
      return u.name;
    } catch (_) {
      return 'مستخدم #$id';
    }
  }

  Future<void> _openAddAlloweeSheet() async {
    final phone = TextEditingController();
    final capReq = TextEditingController();
    final capDaily = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('إضافة شخص مسموح له بطلب الدفع', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('حدد لكل شخص سقفاً لكل طلب وسقفاً يومياً — يستطيع إرسال طلب دفع عنك توافق عليه',
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx), height: 1.5), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم هاتف الشخص (مسجل في المنصة)', prefixIcon: Icon(Icons.person_add_rounded)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: capReq,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'سقف كل طلب (ر.ي — 0 = بلا سقف)', prefixIcon: Icon(Icons.speed_rounded)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: capDaily,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'سقف يومي (ر.ي — 0 = بلا سقف)', prefixIcon: Icon(Icons.date_range_rounded)),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.check_rounded),
                label: const Text('حفظ الصلاحية'),
                onPressed: () async {
                  final app = ctx.read<AppState>();
                  try {
                    final target = await app.eng.userByPhone(await app.fin.db, phone.text.trim());
                    final r = await app.fin.pfoSetAllowee(
                      ownerUserId: app.me!.id,
                      allowedUserId: target.id,
                      capPerRequest: int.tryParse(capReq.text) ?? 0,
                      capDaily: int.tryParse(capDaily.text) ?? 0,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) _load();
                  } catch (_) {
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, 'لم يتم العثور على مستخدم بهذا الرقم', error: true);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openRequestSheet() async {
    final phone = TextEditingController();
    final amount = TextEditingController();
    final purpose = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('طلب دفع من شخص', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('فقط من أضافك لقائمة الدفع عنه — يصله طلبك للتوافق عليه',
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم هاتف الدافع', prefixIcon: Icon(Icons.contact_phone_rounded)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'المبلغ (ر.ي)', prefixIcon: Icon(Icons.payments_rounded)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: purpose,
                decoration: const InputDecoration(labelText: 'الغرض (اختياري — مثلاً: فاتورة كهرباء)', prefixIcon: Icon(Icons.description_rounded)),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.outbox_rounded),
                label: const Text('إرسال الطلب'),
                onPressed: () async {
                  final app = ctx.read<AppState>();
                  try {
                    final owner = await app.eng.userByPhone(await app.fin.db, phone.text.trim());
                    final r = await app.fin.pfoRequest(
                      requesterUserId: app.me!.id,
                      ownerUserId: owner.id,
                      amount: int.tryParse(amount.text) ?? 0,
                      purpose: purpose.text.trim().isEmpty ? null : purpose.text.trim(),
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) _load();
                  } catch (_) {
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, 'لم يتم العثور على مستخدم بهذا الرقم', error: true);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _payRequest(PfoRequest r) async {
    Pocket? selected;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => FutureBuilder<List<Pocket>>(
          future: context.read<AppState>().repo.pockets(context.read<AppState>().me!.id),
          builder: (ctx, snap) {
            final pockets = (snap.data ?? []).where((p) => p.currency != null).toList();
            if (selected == null && pockets.isNotEmpty) selected = pockets.first;
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('دفع الطلب ${r.requestNumber}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text('${Money.fmt(r.amount, withSymbol: true, cur: r.currency)}${r.purpose != null ? ' — ${r.purpose}' : ''}',
                      style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  if (pockets.isNotEmpty)
                    PocketPicker(pockets: pockets, selected: selected, onSelect: (p) => setS(() => selected = p)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.volunteer_activism_rounded),
                    label: const Text('ادفع الآن'),
                    onPressed: () async {
                      final app = ctx.read<AppState>();
                      if (selected == null) {
                        toast(ctx, 'اختر الجيب أولاً', error: true);
                        return;
                      }
                      final ok = await confirmMoney(ctx,
                          title: 'تأكيد الدفع عن الآخرين',
                          amountLine: Money.fmt(r.amount, withSymbol: true, cur: r.currency),
                          sub: 'يُحوّل المبلغ من جيبك إلى جيب الطالب فوراً');
                      if (!ok || !ctx.mounted) return;
                      final res = await app.fin.pfoPay(ownerUserId: app.me!.id, requestId: r.id, pocketId: selected!.id);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      toast(context, res.message, error: !res.ok);
                      if (res.ok) _load();
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الدفع عن الآخرين', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: LoadingView())
          : Column(
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: TabBar(
                    controller: _tabs,
                    dividerColor: Colors.transparent,
                    labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                    tabs: const [
                      Tab(text: 'أدفع عنهم', height: 36),
                      Tab(text: 'طلباتي', height: 36),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.person_add_rounded),
                              label: const Text('إضافة شخص + تحديد السقف'),
                              onPressed: _openAddAlloweeSheet,
                            ),
                            const SizedBox(height: 12),
                            if (_allowees.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 32),
                                child: EmptyState(
                                  icon: Icons.group_off_rounded,
                                  title: 'القائمة فارغة',
                                  sub: 'أضف الأشخاص المسموح لهم بطلب الدفع منك وحدد سقوفهم',
                                ),
                              )
                            else
                              ..._allowees.map((a) => FutureBuilder<String?>(
                                    // v16.9.14: اسم الخادم مباشرة عند توفره — صفوف MySQL لا تحمل معرفاً محلياً
                                    future: a.allowedName != null && a.allowedName!.isNotEmpty
                                        ? Future<String?>.value(a.allowedName)
                                        : _userNameById(a.allowedUserId),
                                    builder: (ctx, snap) {
                                      final name = snap.data ?? '...';
                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: cs.surface,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
                                        ),
                                        child: Row(
                                          children: [
                                            CircleAvatar(
                                              radius: 18,
                                              backgroundColor: cs.primary.withValues(alpha: 0.12),
                                              child: Icon(Icons.person_rounded, size: 18, color: cs.primary),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                                  Text(
                                                    'سقف الطلب: ${a.capPerRequest > 0 ? Money.fmt(a.capPerRequest, withSymbol: true) : 'بلا سقف'} • اليومي: ${a.capDaily > 0 ? Money.fmt(a.capDaily, withSymbol: true) : 'بلا سقف'}',
                                                    style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              icon: Icon(Icons.delete_outline_rounded, size: 19, color: A2Z.destructiveOf(context)),
                                              onPressed: () async {
                                                final app = context.read<AppState>();
                                                final r = await app.fin.pfoRemoveAllowee(ownerUserId: app.me!.id, rowId: a.id);
                                                if (!mounted) return;
                                                toast(context, r.message, error: !r.ok);
                                                if (r.ok) _load();
                                              },
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  )),
                            const SizedBox(height: 10),
                            const SectionHead(icon: Icons.inbox_rounded, title: 'طلبات الدفع الواردة إليك'),
                            if (_incoming.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                child: Text('لا توجد طلبات واردة', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                              )
                            else
                              ..._incoming.map((r) => FutureBuilder<String?>(
                                    // v16.9.14: اسم الطالب من الخادم مباشرة عند توفره
                                    future: r.peerName != null && r.peerName!.isNotEmpty
                                        ? Future<String?>.value(r.peerName)
                                        : _userNameById(r.requesterUserId),
                                    builder: (ctx, snap) {
                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: cs.surface,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    '${snap.data ?? '...'} يطلب ${Money.fmt(r.amount, withSymbol: true, cur: r.currency)}',
                                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: (r.status == 'PAID'
                                                            ? A2Z.okOf(context)
                                                            : r.status == 'PENDING'
                                                                ? A2Z.warnOf(context)
                                                                : A2Z.destructiveOf(context))
                                                        .withValues(alpha: 0.12),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Text(r.statusLabelAr, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900)),
                                                ),
                                              ],
                                            ),
                                            if (r.purpose != null && r.purpose!.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(top: 4),
                                                child: Text('الغرض: ${r.purpose}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                                              ),
                                            if (r.status == 'PENDING') ...[
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: OutlinedButton.icon(
                                                      icon: const Icon(Icons.close_rounded, size: 16),
                                                      label: const Text('رفض'),
                                                      onPressed: () async {
                                                        final app = context.read<AppState>();
                                                        final res = await app.fin.pfoRespond(ownerUserId: app.me!.id, requestId: r.id, approve: false);
                                                        if (!mounted) return;
                                                        toast(context, res.message, error: !res.ok);
                                                        if (res.ok) _load();
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: FilledButton.icon(
                                                      icon: const Icon(Icons.check_rounded, size: 16),
                                                      label: const Text('موافقة'),
                                                      onPressed: () async {
                                                        final app = context.read<AppState>();
                                                        final res = await app.fin.pfoRespond(ownerUserId: app.me!.id, requestId: r.id, approve: true);
                                                        if (!mounted) return;
                                                        toast(context, res.message, error: !res.ok);
                                                        if (res.ok) _load();
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                            if (r.status == 'APPROVED') ...[
                                              const SizedBox(height: 8),
                                              FilledButton.icon(
                                                icon: const Icon(Icons.volunteer_activism_rounded, size: 16),
                                                label: const Text('ادفع الآن'),
                                                onPressed: () => _payRequest(r),
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                  )),
                          ],
                        ),
                      ),
                      RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.outbox_rounded),
                              label: const Text('طلب دفع من شخص'),
                              onPressed: _openRequestSheet,
                            ),
                            const SizedBox(height: 12),
                            if (_mine.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 32),
                                child: EmptyState(
                                  icon: Icons.inbox_rounded,
                                  title: 'لا طلبات بعد',
                                  sub: 'اطلب دفع فاتورتك أو مشترياتك من شخص أضافك لقائمته',
                                ),
                              )
                            else
                              ..._mine.map((r) => Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: cs.surface,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${r.requestNumber} — ${Money.fmt(r.amount, withSymbol: true, cur: r.currency)}',
                                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                              Text(r.statusLabelAr, style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
