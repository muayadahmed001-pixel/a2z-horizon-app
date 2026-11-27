// ============================================================
// A2Z HORIZON — الأنشطة: طلباتي + سجل القيود المصغر + تتبع الطلب
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class ActivitiesScreen extends StatelessWidget {
  const ActivitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'الأنشطة'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<Order>>(
          future: app.fetchMyOrders(),
          builder: (context, snap) {
            final orders = snap.data ?? [];
            if (orders.isEmpty) {
              return ListView(children: const [SizedBox(height: 120), EmptyState(icon: '🧾', title: 'لا طلبات بعد', sub: 'أول طلب لك في السوق سيظهر هنا مع دورة حياته الكاملة')]);
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionHead(icon: '🛍️', title: 'طلباتي', sub: '${orders.length} طلب — اضغط أي طلب لتتبعه'),
                ...orders.map((o) => _OrderCard(o: o)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order o;
  const _OrderCard({required this.o});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([app.repo.store(o.storeId), app.repo.orderItems(o.id)]),
      builder: (context, snap) {
        final storeName = snap.hasData ? (snap.data![0] as Store).name : '…';
        final items = snap.hasData ? (snap.data![1] as List<OrderItem>) : <OrderItem>[];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(A2Z.rLg),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: o.id))),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${o.code} • $storeName', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  StatusChip(OrderStatus.labels[o.status] ?? o.status, tone: orderStatusTone(o.status), small: true),
                ]),
                const SizedBox(height: 6),
                Text(items.map((i) => '${i.name} ×${i.qty}').join(' • '), style: const TextStyle(fontSize: 12, color: A2Z.ink3), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Row(children: [
                  Text(Money.fmt(o.total + o.deliveryFee, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, fontFamily: 'A2Z')),
                  const SizedBox(width: 8),
                  StatusChip(o.paymentMethod == 'WALLET' ? 'محفظة (ضمان)' : 'نقداً', tone: o.paymentMethod == 'WALLET' ? 'info' : 'warn', small: true),
                  const Spacer(),
                  Text(Dates.ago(o.createdAt), style: const TextStyle(fontSize: 10.5, color: A2Z.inkSoft)),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}

// ==================== شاشة النجاح بعد الدفع ====================
class OrderSuccessScreen extends StatelessWidget {
  final int orderId;
  const OrderSuccessScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88, height: 88,
                decoration: const BoxDecoration(color: A2Z.okSoft, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Text('✅', style: TextStyle(fontSize: 40)),
              ),
              const SizedBox(height: 18),
              const Text('أُنشئ الطلب بنجاح!', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
              const SizedBox(height: 8),
              const Text('حالة الطلب: بانتظار تأكيد المتجر\nستصلك إشعارات كل خطوة — والمبلغ محفوظ في أمانة المنصة حتى التسليم',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: A2Z.ink3, height: 1.8)),
              const SizedBox(height: 22),
              FilledButton(onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: orderId))), child: const Text('تتبع الطلب')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('متابعة التسوق')),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== تتبع الطلب ====================
class OrderTrackingScreen extends StatelessWidget {
  final int orderId;
  const OrderTrackingScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('تتبع الطلب')),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([app.repo.order(orderId), app.repo.orderItems(orderId)]),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView();
          final rawOrder = snap.data![0];
          if (rawOrder == null) {
            return const Center(child: Text('الطلب غير موجود أو تم حذفه'));
          }
          final o = rawOrder as Order;
          final items = (snap.data![1] as List<OrderItem>?) ?? [];
          final stages = [
            ('بانتظار تأكيد المتجر', Icons.storefront_outlined),
            ('التحضير في المطبخ', Icons.soup_kitchen_outlined),
            ('الكابتن في الطريق للمتجر', Icons.directions_bike_outlined),
            ('استلام الطلب من المتجر', Icons.shopping_bag_outlined),
            ('الكابتن في الطريق لموقعك', Icons.local_shipping_outlined),
            ('تم التسليم واكتمال الضمان', Icons.celebration_outlined),
          ];
          int currentIdx = switch (o.stage) {
            'PENDING' => 0,
            'ACCEPTED' || 'PREPARING' => 1,
            'READY_FOR_PICKUP' || 'HEADING_TO_STORE' => 2,
            'ARRIVED_STORE' || 'PICKED_UP' => 3,
            'HEADING_TO_CLIENT' || 'ARRIVED_CLIENT' => 4,
            'DELIVERED' => 5,
            _ => switch (o.status) {
              OrderStatus.pending => 0,
              OrderStatus.confirmed => 1,
              OrderStatus.inDelivery => 4,
              OrderStatus.delivered => 5,
              _ => 0,
            },
          };
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ===== رمز الاستلام السري PIN =====
              if (o.status != OrderStatus.cancelled && o.status != OrderStatus.delivered)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [A2Z.primary.withValues(alpha: 0.12), A2Z.royalSoft],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.primary, width: 1.5),
                    boxShadow: [
                      BoxShadow(color: A2Z.primary.withValues(alpha: 0.1), blurRadius: 10, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.vpn_key_rounded, color: A2Z.primary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'رمز استلامك السري (Delivery PIN)',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.navyDark),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: A2Z.line, width: 1.5),
                        ),
                        child: Text(
                          o.deliveryPin.split('').join('   '),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 26,
                            letterSpacing: 4,
                            fontFamily: 'monospace',
                            color: A2Z.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '🔒 أعطِ هذا الرمز للكابتن فقط عند استلام طلبك يداً بيد للإفراج عن الضمان المالي',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: A2Z.ink3, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),

              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(o.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                  StatusChip(OrderStatus.labels[o.status] ?? o.status, tone: orderStatusTone(o.status)),
                ]),
                const SizedBox(height: 10),
                ...items.map((i) => KV('${i.name} ×${i.qty}', Money.fmt(i.price * i.qty, withSymbol: true))),
                const Divider(height: 18),
                KV('أجرة التوصيل', Money.fmt(o.deliveryFee, withSymbol: true)),
                KV('الإجمالي', Money.fmt(o.total + o.deliveryFee, withSymbol: true), bold: true, vColor: A2Z.primary),
                KV('طريقة الدفع', o.paymentMethod == 'WALLET' ? 'محفظة (مبالغ محجوزة في الأمانة)' : 'نقداً عند الاستلام'),
                KV('العنوان', o.address),
                if (o.note.isNotEmpty) KV('ملاحظة', o.note),
                KV('أُنشئ', Dates.fmtFull(o.createdAt)),
              ]))),
              const SizedBox(height: 16),

              // تقييم الطلب عند الاكتمال
              if (o.status == OrderStatus.delivered) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.line),
                  ),
                  child: o.clientRating != null
                      ? Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                5,
                                (i) => Icon(
                                  i < o.clientRating!.toInt() ? Icons.star : Icons.star_border,
                                  color: Colors.amber,
                                  size: 26,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'تقييمك: ${o.clientRating!.toInt()} من 5 ⭐',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            if (o.clientReview != null && o.clientReview!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text('"${o.clientReview!}"', style: const TextStyle(fontSize: 12, color: A2Z.ink3, fontStyle: FontStyle.italic)),
                            ],
                          ],
                        )
                      : Column(
                          children: [
                            const Text('كيف كانت تجربة طلبك؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                            const SizedBox(height: 4),
                            const Text('رأيك يساعدنا في تحسين جودة المتاجر والكباتن', style: TextStyle(fontSize: 11.5, color: A2Z.ink3)),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () => _showRatingDialog(context, app, o.id),
                              icon: const Icon(Icons.star_outline),
                              label: const Text('تقييم المتجر والكابتن ⭐'),
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
              ],

              if (o.status == OrderStatus.cancelled)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: A2Z.badSoft, borderRadius: BorderRadius.circular(A2Z.rLg)),
                  child: const Text('أُلغي هذا الطلب — إن كان مدفوعاً بالمحفظة عُد المبلغ كاملاً لمحفظتك', style: TextStyle(color: A2Z.destructive, fontWeight: FontWeight.w700, fontSize: 13), textAlign: TextAlign.center),
                )
              else ...[
                SectionHead(icon: '🚦', title: 'دورة حياة الطلب'),
                ...stages.asMap().entries.map((e) => _Stage(
                      title: e.value.$1,
                      icon: e.value.$2,
                      done: currentIdx >= e.key,
                      active: currentIdx == e.key,
                      last: e.key == stages.length - 1,
                    )),
                if (currentIdx <= 1) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await confirmMoney(context, title: 'إلغاء الطلب', amountLine: o.paymentMethod == 'WALLET' ? 'يُعاد ${Money.fmt(o.total + o.deliveryFee, withSymbol: true)} لمحفظتك' : 'لا مبالغ محجوزة', sub: 'لا يمكن الإلغاء بعد انطلاق التوصيل', confirmLabel: 'إلغاء الطلب', danger: true);
                      if (!ok || !context.mounted) return;
                      final r = await app.orders.cancelByCustomer(userId: app.me!.id, orderId: o.id);
                      if (!context.mounted) return;
                      toast(context, r.message, error: !r.ok);
                      app.bump();
                    },
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('إلغاء الطلب'),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _showDisputeDialog(context, app, o),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: A2Z.ink,
                    side: const BorderSide(color: A2Z.line),
                  ),
                  icon: const Icon(Icons.gavel_outlined, size: 18),
                  label: const Text('تقديم شكوى أو نزاع ⚖️', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _showDisputeDialog(BuildContext context, AppState app, Order order) {
    final reasonCtrl = TextEditingController();
    final amountCtrl = TextEditingController(text: Money.fmt(order.total + order.deliveryFee, withSymbol: false));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تقديم شكوى / نزاع على الطلب ${order.code}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
              const SizedBox(height: 6),
              const Text('يتم تحويل الشكوى إلى مكتب الوساطة والنزاعات لدى إدارة المنصة للتحقيق والبت المالي العادل ⚖️',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: A2Z.ink3)),
              const SizedBox(height: 14),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'سبب الشكوى أو النزاع بالتفصيل',
                  hintText: 'مثال: نقص في الأصناف المستلمة، أو تأخر شديد، أو تلف بالمنتج...',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'مبلغ التعويض المطلوب (ر.ي)',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final reason = reasonCtrl.text.trim();
                  if (reason.isEmpty) {
                    toast(ctx, 'يرجى كتابة سبب النزاع', error: true);
                    return;
                  }
                  final amt = Money.parse(amountCtrl.text);
                  final res = await app.orders.createDispute(
                    complainantUserId: app.me!.id,
                    respondentUserId: order.storeId,
                    orderId: order.id,
                    reason: reason,
                    amount: amt,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, res.message, error: !res.ok);
                  if (res.ok) app.bump();
                },
                child: const Text('رفع النزاع لمكتب الوساطة ⚖️'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRatingDialog(BuildContext context, AppState app, int orderId) {
    int rating = 5;
    final review = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('تقييم تجربة الطلب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (i) => IconButton(
                      onPressed: () => setS(() => rating = i + 1),
                      icon: Icon(i < rating ? Icons.star : Icons.star_border, color: Colors.amber, size: 36),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: review, maxLines: 2, decoration: const InputDecoration(labelText: 'اكتب ملاحظتك (اختياري)')),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final r = await app.orders.clientRateOrder(customerId: app.me!.id, orderId: orderId, rating: rating.toDouble(), review: review.text.trim());
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    app.bump();
                  },
                  child: const Text('إرسال التقييم'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool done;
  final bool active;
  final bool last;

  const _Stage({required this.title, required this.icon, required this.done, required this.active, required this.last});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(children: [
        Column(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(color: done ? A2Z.primary : A2Z.muted, shape: BoxShape.circle, border: active ? Border.all(color: A2Z.primaryContainer, width: 4) : null),
            child: Icon(done ? Icons.check : icon, size: 17, color: done ? Colors.white : A2Z.inkSoft),
          ),
          if (!last) Expanded(child: Container(width: 2, color: done ? A2Z.primary : A2Z.line)),
        ]),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Text(title, style: TextStyle(fontWeight: active ? FontWeight.w900 : FontWeight.w600, fontSize: 13.5, color: done ? A2Z.ink : A2Z.inkSoft)),
        ),
      ]),
    );
  }
}
