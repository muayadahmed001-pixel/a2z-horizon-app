// ============================================================
// A2Z HORIZON — إهداء سلة مشتريات (REQ العميل 2/12)
// «الأهداء نوعين: قسيمة غير قابلة للاسترداد النقدي أو إهداء سلة
// مشتريات بحيث يدخل اسم وعنوان وموقع المستلم ورقم هاتفه، وبعدين
// يتسوق من المحلات ويدفع، والتسليم والتوصيل على حسب إذا اختار
// تسوق من متجر واحد يوفر توصيل أو من عدة متاجر وتوصيل المنصة»
// + «اقفال الطلب برمز يصل الشخص المستلم ويسلمه لمندوب التوصيل
// علشان يقفل الطلب»
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import 'customer_ops.dart' show PocketPicker;

class GiftBasketPage extends StatefulWidget {
  const GiftBasketPage({super.key});

  @override
  State<GiftBasketPage> createState() => _GiftBasketPageState();
}

class _GiftBasketPageState extends State<GiftBasketPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<GiftBasket> _items = [];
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
      final items = await app.fin.myGiftBaskets(app.me!.id);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateSheet() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final address = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    Pocket? selected;
    String mode = 'SINGLE_STORE';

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
                      const Text('إهداء سلة مشتريات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18), textAlign: TextAlign.center),
                      const SizedBox(height: 4),
                      Text('يحجز الرصيد باسم المستلم — يتسوق ويدفع من السلة',
                          style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
                      const SizedBox(height: 14),
                      TextField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'اسم المستلم كاملاً', prefixIcon: Icon(Icons.person_rounded)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phone,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'رقم هاتف المستلم (إذا مسجل في المنصة تصله تنبيه)',
                          prefixIcon: Icon(Icons.phone_rounded),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: address,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'عنوان المستلم (المدينة — الحي — الشارع)',
                          prefixIcon: Icon(Icons.location_on_rounded),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        key: ValueKey('gift-basket-delivery-$mode'),
                        initialValue: mode,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'التوصيل',
                          prefixIcon: const Icon(Icons.local_shipping_rounded, size: 18),
                          filled: true,
                          fillColor: A2Z.softBgOf(ctx),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'SINGLE_STORE',
                            child: Row(children: [
                              Icon(Icons.storefront_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('توصيل المتجر (متجر واحد)')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'PLATFORM',
                            child: Row(children: [
                              Icon(Icons.local_shipping_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('توصيل المنصة (عدة متاجر)')),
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
                        decoration: InputDecoration(labelText: 'قيمة السلة ($cur)', prefixIcon: const Icon(Icons.shopping_basket_rounded)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: note,
                        decoration: const InputDecoration(labelText: 'رسالة إهداء (اختياري)', prefixIcon: Icon(Icons.favorite_outline)),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        icon: const Icon(Icons.volunteer_activism_rounded),
                        label: const Text('إنشاء السلة وحجز الرصيد'),
                        onPressed: () async {
                          final app = ctx.read<AppState>();
                          final amt = Money.parseCur(amount.text, cur: cur);
                          if (amt <= 0) {
                            toast(ctx, 'أدخل قيمة صحيحة', error: true);
                            return;
                          }
                          final ok = await confirmMoney(ctx,
                              title: 'مراجعة سلة الإهداء',
                              amountLine: '${Money.fmt(amt, withSymbol: true, cur: cur)} لـ${name.text.trim()}',
                              sub: 'يُحجز المبلغ من جيبك حتى يتسوق المستلم — يمكن إلغاؤها قبل الاستخدام',
                              confirmLabel: 'إنشاء');
                          if (!ok || !ctx.mounted) return;
                          final r = await app.fin.createGiftBasket(
                            senderUserId: app.me!.id,
                            pocketId: selected!.id,
                            amount: amt,
                            recipientName: name.text,
                            recipientPhone: phone.text,
                            recipientAddress: address.text,
                            deliveryMode: mode,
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
    // v16.46.3 (أداء): الصفحة تقرأ me فقط — select بدل watch فلا تُعاد بناءها
    // مع كل notifyListeners (سلة/أرصدة) بل عند تغيّر المستخدم فقط
    final me = context.select<AppState, User?>((s) => s.me);
    final sent = _items.where((g) => g.senderUserId == me?.id).toList();
    final received = _items.where((g) => g.senderUserId != me?.id).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('إهداء سلة مشتريات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'gift_add',
        onPressed: _openCreateSheet,
        icon: const Icon(Icons.shopping_basket_rounded),
        label: const Text('سلة جديدة', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
            ),
            child: TabBar(
              controller: _tabs,
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
              tabs: const [
                Tab(text: 'أرسلتها', height: 36),
                Tab(text: 'استلمتها', height: 36),
              ],
            ),
          ),
          Expanded(
            child: _loading
                // v16.46.3: هيكل قائمة بدل الدوار — السلات بطاقات معروفة الشكل
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 24, 16, 32),
                      child: A2ZSkeletonList(count: 3),
                    ),
                  )
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _buildList(sent, emptyMsg: 'لم تُهدِ سلاتاً بعد — أنشئ سلة واكتب بيانات المستلم'),
                      _buildList(received, emptyMsg: 'لا توجد سلات مستلمة — سلة الإهداء تصلك هنا مع تنبيه فوري'),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<GiftBasket> list, {required String emptyMsg}) {
    final cs = Theme.of(context).colorScheme;
    if (list.isEmpty) {
      return ListView(children: [Padding(padding: const EdgeInsets.symmetric(vertical: 48), child: EmptyState(icon: Icons.shopping_basket_rounded, title: 'لا سلات', sub: emptyMsg))]);
    }
    final me = context.read<AppState>().me;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          for (final g in list)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: g.usable ? A2Z.okOf(context).withValues(alpha: 0.5) : cs.outline.withValues(alpha: 0.5),
                  width: g.usable ? 1.4 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: (g.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.shopping_basket_rounded, color: g.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${Money.fmt(g.remaining, withSymbol: true, cur: g.currency)} متبقية', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                            Text(
                              '${g.giftNumber} • من أصل ${Money.fmt(g.amount, withSymbol: true, cur: g.currency)}',
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: (g.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(g.statusLabelAr, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: g.usable ? A2Z.okOf(context) : A2Z.ink3Of(context))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('المستلم: ${g.recipientName} • ${_maskPhone(g.recipientPhone)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  if (g.recipientAddress.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('العنوان: ${g.recipientAddress}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('التوصيل: ${g.deliveryModeLabelAr}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                  ),
                  if (g.note != null && g.note!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('«${g.note}»', style: TextStyle(fontSize: 10.5, fontStyle: FontStyle.normal, color: A2Z.ink3Of(context))),
                    ),
                  if (g.senderUserId == me?.id && g.status == 'ACTIVE' && g.spentAmount == 0)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        onPressed: () async {
                          final app = context.read<AppState>();
                          final r = await app.fin.cancelGiftBasket(userId: app.me!.id, giftId: g.id);
                          if (!mounted) return;
                          toast(context, r.message, error: !r.ok);
                          if (r.ok) _load();
                        },
                        icon: Icon(Icons.cancel_outlined, size: 16, color: A2Z.destructiveOf(context)),
                        label: Text('إلغاء السلة', style: TextStyle(fontSize: 11, color: A2Z.destructiveOf(context))),
                      ),
                    ),
                  if (g.senderUserId != me?.id && g.usable)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 15, color: cs.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('اتسوق من السوق واختر «الدفع من سلة الإهداء» عند إتمام الطلب — رمز الإغلاق يصلك على هاتفك ويسلمه المندوب ليغلق الطلب',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant, height: 1.5)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _maskPhone(String p) {
    if (p.length <= 5) return p;
    return '${p.substring(0, 3)}•••${p.substring(p.length - 2)}';
  }
}
