// ============================================================
// A2Z HORIZON — القسائم (REQ العميل 2/12)
// «معك القسائم: إرسال قسيمة عشوائية أو إرسال قسيمة مخصصة برقم
// مستخدم. لكل قسيمة مدة صلاحية معينة ولا تقبل الاسترداد النقدي —
// تُستخدم للدفع والتسوق من خدمات المنصة أو استلام قسيمة.
// القسائم هي الإهداء: تهدي شخص آخر قسيمة. نحن كمنصة ممكن نعمل
// قسائم تسويقية وكذلك أصحاب المتاجر — والقسيمة مقفلة على المتجر
// فلا تقبل الدفع في متجر ثاني»
//
// v16.21 (واجهات العميل — التفعيل والترقية): الصفحة مركّبة الآن من
// بوابة العميل — تبويبان «قسائمي | أرسلتها» مع بطاقة قسيمة كاملة
// (المتبقي بارز عند الاستخدام الجزئي + شارة «باقٍ رصيد»)، والضغط على
// البطاقة يفتح ورقة QR كبير للرمز، وزر «مسح قسيمة QR» في الرأس يطالب
// قسيمة برمزها (claimVoucherByCode) إن كانت نشطة وغير مهدية لمستخدم
// آخر — والبطاقة والورقة والماسح كلها عامة ليستعملها تبويب «قسائم»
// في صفحة المكافآت (RewardsPage) بلا تكرار.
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
import '../common/geo_qr_views.dart';
import 'customer_ops.dart' show PocketPicker;

class VouchersPage extends StatefulWidget {
  const VouchersPage({super.key});

  @override
  State<VouchersPage> createState() => _VouchersPageState();
}

class _VouchersPageState extends State<VouchersPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Voucher> _items = [];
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
      final items = await app.fin.myVouchers(app.me!.id);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openSendSheet() async {
    String mode = 'RANDOM';
    final amount = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    Pocket? selected;
    int days = 30;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: FutureBuilder<List<Pocket>>(
            future: context.read<AppState>().repo.pockets(context.read<AppState>().me!.id),
            builder: (ctx, snap) {
              final pockets = (snap.data ?? []).where((p) => p.currency != null).toList();
              if (selected == null && pockets.isNotEmpty) selected = pockets.first;
              final cur = selected?.currency ?? 'YER';
              return Container(
                padding: const EdgeInsets.all(20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('إرسال قسيمة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18), textAlign: TextAlign.center),
                      const SizedBox(height: 4),
                      Text('قسيمة = قيمة مخزنة برمز — للدفع والتسوق فقط ولا تُسترد نقداً',
                          style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx), height: 1.5), textAlign: TextAlign.center),
                      const SizedBox(height: 14),
                      // v16.4x: نوع القسيمة ومدة صلاحيتها في قائمة منسدلة بدل شرائح
                      DropdownButtonFormField<String>(
                        key: ValueKey('voucher-mode-$mode'),
                        initialValue: mode,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'نوع القسيمة',
                          filled: true,
                          fillColor: A2Z.softBgOf(ctx),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'RANDOM',
                            child: Row(children: [
                              Icon(Icons.shuffle_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('عشوائية — رمز تشاركه لأي مستلم')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'CUSTOM',
                            child: Row(children: [
                              Icon(Icons.phone_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('مخصصة — برقم هاتف مستخدم')),
                            ]),
                          ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setS(() => mode = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      if (pockets.isNotEmpty) ...[
                        PocketPicker(pockets: pockets, selected: selected, onSelect: (p) => setS(() => selected = p)),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: amount,
                        textDirection: TextDirection.ltr,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
                        decoration: InputDecoration(labelText: 'قيمة القسيمة ($cur)', prefixIcon: const Icon(Icons.local_offer_rounded)),
                      ),
                      if (mode == 'CUSTOM') ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: phone,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'رقم هاتف المستلم (يصل تنبيه فوري)',
                            prefixIcon: Icon(Icons.phone_rounded),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        key: ValueKey('voucher-days-$days'),
                        initialValue: days,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'مدة الصلاحية',
                          prefixIcon: const Icon(Icons.schedule_rounded, size: 18),
                          filled: true,
                          fillColor: A2Z.softBgOf(ctx),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: [
                          for (final d in const [7, 30, 60, 90])
                            DropdownMenuItem(
                              value: d,
                              child: Row(children: [
                                const Icon(Icons.event_available_rounded, size: 17),
                                const SizedBox(width: 8),
                                Expanded(child: Text('$d يوم')),
                              ]),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setS(() => days = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: note,
                        decoration: const InputDecoration(labelText: 'ملاحظة (اختياري — مثلاً: عيدية سعيد)', prefixIcon: Icon(Icons.sticky_note_2_outlined)),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        icon: const Icon(Icons.card_giftcard_rounded),
                        label: const Text('إصدار القسيمة'),
                        onPressed: () async {
                          final app = ctx.read<AppState>();
                          final amt = Money.parseCur(amount.text, cur: cur);
                          if (amt <= 0) {
                            toast(ctx, 'أدخل قيمة صحيحة', error: true);
                            return;
                          }
                          final ok = await confirmMoney(ctx,
                              title: 'مراجعة إصدار القسيمة',
                              amountLine: '${Money.fmt(amt, withSymbol: true, cur: cur)} — صالحة $days يوم',
                              sub: 'يُخصم المبلغ من جيبك إلى أمانة القسائم — القسيمة غير قابلة للاسترداد النقدي',
                              confirmLabel: 'إصدار');
                          if (!ok || !ctx.mounted) return;
                          final r = await app.fin.createVoucher(
                            issuerUserId: app.me!.id,
                            mode: mode,
                            amount: amt,
                            pocketId: selected!.id,
                            recipientPhone: mode == 'CUSTOM' ? phone.text : null,
                            expiresInDays: days,
                            note: note.text.trim().isEmpty ? null : note.text.trim(),
                          );
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          toast(context, r.message, error: !r.ok);
                          if (r.ok) _load();
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // v16.46.3 (أداء): الصفحة تقرأ me فقط — select بدل watch فلا تُعاد بناءها
    // مع كل notifyListeners (سلة/أرصدة) بل عند تغيّر المستخدم فقط
    final me = context.select<AppState, User?>((s) => s.me);
    final mine = _items.where((v) => v.senderUserId == me?.id).toList();
    final received = _items.where((v) => v.senderUserId != me?.id).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('القسائم', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        elevation: 0,
        // v16.21: مسح قسيمة QR — مطالبة قسيمة برمزها إن كانت نشطة وغير مهدية
        actions: [
          IconButton(
            tooltip: 'مسح قسيمة QR',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () => openVoucherClaimScanner(context, onClaimed: _load),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'voucher_add',
        onPressed: _openSendSheet,
        icon: const Icon(Icons.card_giftcard_rounded),
        label: const Text('إرسال قسيمة', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: Column(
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
              labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
              tabs: const [
                Tab(text: 'قسائمي', height: 36),
                Tab(text: 'أرسلتها', height: 36),
              ],
            ),
          ),
          Expanded(
            child: _loading
                // v16.46.3: هيكل قائمة بدل الدوار — القسائم بطاقات معروفة الشكل
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 24, 16, 32),
                      child: A2ZSkeletonList(count: 3),
                    ),
                  )
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _buildList(
                        received.isEmpty && mine.isEmpty ? _items.where((v) => v.senderUserId == null).toList() : received,
                        emptyMsg: 'لا توجد قسائم في رصيدك — قسائم الإهداء تصلك هنا مع تنبيه، أو امسح رمز قسيمة من زر «مسح قسيمة QR» بالأعلى',
                      ),
                      _buildList(mine, emptyMsg: 'لم تُرسل قسائم بعد — اهدِ شخصاً قسيمة من زر «إرسال قسيمة»'),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<Voucher> list, {required String emptyMsg}) {
    if (list.isEmpty) {
      return ListView(children: [Padding(padding: const EdgeInsets.symmetric(vertical: 48), child: EmptyState(icon: Icons.local_offer_rounded, title: 'لا قسائم', sub: emptyMsg))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          for (final v in list)
            VoucherCard(
              v: v,
              isSender: v.senderUserId == context.select<AppState, User?>((s) => s.me)?.id,
              onChanged: _load,
            ),
        ],
      ),
    );
  }
}

// ============================================================
// بطاقة قسيمة — عامة (تستعملها هذه الصفحة وتبويب «قسائم» في مكافآتي)
// الضغط على البطاقة يفتح ورقة QR كبير للرمز (showVoucherQrSheet)
// ============================================================
class VoucherCard extends StatelessWidget {
  final Voucher v;
  final bool isSender; // المرسل = أنت → يظهر زر إلغاء/استرجاع القيمة
  final VoidCallback? onChanged; // إعادة التحميل بعد إلغاء/مطالبة

  const VoucherCard({super.key, required this.v, required this.isSender, this.onChanged});

  String _dayOnly(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  Color _statusColor(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (v.usable) return A2Z.okOf(context);
    if (v.status == 'REDEEMED') return cs.primary;
    return A2Z.destructiveOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final statusColor = _statusColor(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: v.usable ? A2Z.okOf(context).withValues(alpha: 0.5) : cs.outline.withValues(alpha: 0.5),
          width: v.usable ? 1.4 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          // v16.21: الضغط على البطاقة → ورقة QR للرمز
          onTap: () => showVoucherQrSheet(context, v),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: (v.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(v.usable ? Icons.redeem_rounded : Icons.redeem_outlined, color: v.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Money.fmt(v.amount, withSymbol: true, cur: v.currency),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                          Text(
                            '${v.kindLabelAr} • صالحة حتى ${_dayOnly(v.expiresAt)}',
                            style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(v.statusLabelAr, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: statusColor)),
                        ),
                        // شارة «باقٍ رصيد» عند الاستخدام الجزئي (PARTIAL)
                        if (v.status == 'PARTIAL') ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: A2Z.okOf(context).withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('باقٍ رصيد', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: A2Z.okOf(context))),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                // v16.20: الاستخدام الجزئي — المتبقي بارز مع القيمة الأصلية
                if (v.usedAmount > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: A2Z.okOf(context).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.account_balance_wallet_rounded, size: 14, color: A2Z.okOf(context)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'المتبقي: ${Money.fmt(v.remainingAmount, withSymbol: true, cur: v.currency)} من ${Money.fmt(v.amount, withSymbol: true, cur: v.currency)}',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.okOf(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: A2Z.softBgOf(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          v.code,
                          style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, letterSpacing: 1.5, fontSize: 13),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'نسخ الرمز',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: v.code));
                        if (!context.mounted) return;
                        toast(context, 'نُسخ رمز القسيمة');
                      },
                    ),
                    if (isSender && v.status == 'ACTIVE')
                      IconButton(
                        tooltip: 'إلغاء وإرجاع القيمة',
                        icon: Icon(Icons.cancel_outlined, size: 19, color: A2Z.destructiveOf(context)),
                        onPressed: () async {
                          final app = context.read<AppState>();
                          final r = await app.fin.cancelVoucher(userId: app.me!.id, voucherId: v.id);
                          if (!context.mounted) return;
                          toast(context, r.message, error: !r.ok);
                          if (r.ok) onChanged?.call();
                        },
                      ),
                  ],
                ),
                if (v.storeId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(Icons.store_rounded, size: 13, color: A2Z.warnOf(context)),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text('مقفلة على متجر #${v.storeId} — لا تُقبل الدفع في متجر آخر',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: A2Z.warnOf(context))),
                        ),
                      ],
                    ),
                  ),
                if (v.note != null && v.note!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('«${v.note}»', style: TextStyle(fontSize: 10.5, fontStyle: FontStyle.normal, color: A2Z.ink3Of(context))),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('غير قابلة للاسترداد النقدي — للدفع والتسوق فقط. اضغط البطاقة لعرض رمز QR أو أدخل الرمز في خانة «قسيمة» عند الدفع',
                      style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context), height: 1.5)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ورقة QR للقسيمة — رمز كبير قابل للمسح + الرمز نصاً + نسخ
// (QrVisual من widgets.dart — نفس كود QR الحقيقي المستعمل في شاشات المتاجر)
// ============================================================
Future<void> showVoucherQrSheet(BuildContext context, Voucher v) {
  String dayOnly(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('قسيمتك جاهزة للدفع', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(
                '${Money.fmt(v.amount, withSymbol: true, cur: v.currency)} • ${v.kindLabelAr} • ${v.statusLabelAr}',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Center(child: QrVisual(text: v.code, size: 190)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(ctx),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  v.code,
                  style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, letterSpacing: 2, fontSize: 14),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 8),
              if (v.usedAmount > 0)
                Text(
                  'المتبقي: ${Money.fmt(v.remainingAmount, withSymbol: true, cur: v.currency)} من ${Money.fmt(v.amount, withSymbol: true, cur: v.currency)} — استخدام جزئي',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.okOf(ctx)),
                  textAlign: TextAlign.center,
                ),
              if (v.storeId != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('مقفلة على متجر #${v.storeId} — لا تُقبل الدفع في متجر آخر',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.warnOf(ctx)), textAlign: TextAlign.center),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('صالحة حتى ${dayOnly(v.expiresAt)} — غير قابلة للاسترداد النقدي',
                    style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('نسخ الرمز'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: v.code));
                        if (!ctx.mounted) return;
                        toast(ctx, 'نُسخ رمز القسيمة');
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('تم'),
                      onPressed: () => Navigator.pop(ctx),
                    ),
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

// ============================================================
// مسح قسيمة QR + المطالبة — الماسح الذكي (إدخال يدوي بدون كاميرا على
// الويب + فك EMVCo) والرمز الممسوح يُطالب به فوراً عبر claimVoucherByCode
// إن كانت القسيمة نشطة وغير مهدية لمستخدم آخر.
// ============================================================
Future<void> openVoucherClaimScanner(BuildContext context, {VoidCallback? onClaimed}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true, // الماسح صفحة Scaffold كاملة الارتفاع — كما أوراق المنصة الكاملة
    builder: (sheetCtx) => A2ZQrScannerSheet(
      title: 'مسح قسيمة QR',
      onScanned: (code) => _claimScannedCode(context, code, onClaimed: onClaimed),
    ),
  );
}

void _claimScannedCode(BuildContext context, String code, {VoidCallback? onClaimed}) async {
  final app = context.read<AppState>();
  // الماسح يطبّع الرمز في المُحرك (مع/بلا بادئة «A2Z-») — نمرره كما مُسح
  final r = await app.fin.claimVoucherByCode(userId: app.me!.id, code: code);
  if (!context.mounted) return;
  await _showClaimResultSheet(context, r, onClaimed: onClaimed);
}

Future<void> _showClaimResultSheet(BuildContext context, OpResult r, {VoidCallback? onClaimed}) {
  final code = (r.data['code'] ?? '') as String;
  final amount = ((r.data['amount'] ?? 0) as num).toInt();
  final cur = (r.data['currency'] ?? 'YER') as String;
  final remaining = ((r.data['remaining'] ?? 0) as num).toInt();
  final expiresAt = (r.data['expiresAt'] ?? '') as String;

  return showModalBottomSheet(
    context: context,
    builder: (ctx) => Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: r.ok ? A2Z.okSoftOf(ctx) : A2Z.badSoftOf(ctx),
              shape: BoxShape.circle,
            ),
            child: Icon(r.ok ? Icons.check_rounded : Icons.info_rounded, size: 34, color: r.ok ? A2Z.okOf(ctx) : A2Z.destructiveOf(ctx)),
          ),
          const SizedBox(height: 14),
          Text(
            r.ok ? 'وجدنا قسيمة وأُضيفت لرصيدك' : 'تعذّرت مطالبة القسيمة',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(r.message, style: TextStyle(fontSize: 12.5, color: A2Z.ink2), textAlign: TextAlign.center),
          if (r.ok && code.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(ctx),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                code,
                style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, letterSpacing: 2, fontSize: 14),
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'القيمة: ${Money.fmt(amount, withSymbol: true, cur: cur)} — المتبقي: ${Money.fmt(remaining, withSymbol: true, cur: cur)} — صالحة حتى ${(DateTime.tryParse(expiresAt) != null ? '${DateTime.parse(expiresAt).year}/${DateTime.parse(expiresAt).month.toString().padLeft(2, '0')}/${DateTime.parse(expiresAt).day.toString().padLeft(2, '0')}' : expiresAt)}',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx)),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 14),
          // شرح تدفق المطالبة بالمسح — كيف يعمل ومتى يُقبل
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(ctx),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'كيف تعمل المطالبة بالمسح؟ امسح رمز QR أو أدخل رمز القسيمة يدوياً — إن كانت القسيمة نشطة وغير مهدية لمستخدم آخر ولا رقم هاتف، تُضاف فوراً إلى تبويب «قسائمي» وتستخدم للدفع والتسوق عند الدفع في خانة «قسيمة». أما القسائم المهدية فتُرفض لحماية حق المُهدى إليه.',
              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(ctx), height: 1.6),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('تم'),
            onPressed: () {
              Navigator.pop(ctx);
              if (r.ok) onClaimed?.call();
            },
          ),
        ],
      ),
    ),
  );
}
