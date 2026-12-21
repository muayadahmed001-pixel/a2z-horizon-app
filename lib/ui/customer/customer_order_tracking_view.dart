// ============================================================
// A2Z HORIZON — شاشة تتبع الطلب ودورة حياة التوصيل الحية
// activities-screen.tsx: LiveTracker & OrderTrackingCard
// v16.40 (المرحلة ب1): إعادة بناء على نظام التصميم A2Z Design Language 2.0
// (A2ZPageScaffold + A2ZAppBar + A2ZCard + A2ZSectionHeader + A2ZEmptyState
//  + A2ZErrorState + A2ZLoadingView + رموز الثيم) — وضع فاتح/ليلي.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/geo_qr_views.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart' hide A2ZAppBar;
import '../design/a2z_design.dart';

/// وصف موحد لمرحلة التوصيل يوضح حالتها لقارئات الشاشة.
String customerOrderTrackingStageSemanticsLabel({
  required String title,
  required String state,
}) {
  final stage = title.trim();
  final status = state.trim();
  if (stage.isEmpty) return status;
  if (status.isEmpty) return stage;
  return '$stage، $status';
}

class CustomerOrderTrackingView extends StatefulWidget {
  final int orderId;
  const CustomerOrderTrackingView({super.key, required this.orderId});

  @override
  State<CustomerOrderTrackingView> createState() => _CustomerOrderTrackingViewState();
}

class _CustomerOrderTrackingViewState extends State<CustomerOrderTrackingView> {
  int? _selectedRating;

  static const _stages = [
    ('بانتظار تأكيد المتجر', Icons.storefront_rounded),
    // مرحلة التحضير: تسميتها وأيقونتها تتبعان نشاط المتجر (انظر _prepStage)
    ('التحضير في المطبخ', Icons.restaurant_rounded),
    ('الكابتن في الطريق للمتجر', Icons.two_wheeler_rounded),
    ('استلام الطلب من المتجر', Icons.shopping_bag_rounded),
    ('الكابتن في الطريق لموقعك', Icons.local_shipping_rounded),
    ('تم التسليم واكتمال الضمان', Icons.check_circle_rounded),
  ];

  /// مرحلة التحضير حسب نشاط المتجر — «المطبخ» للمطاعم فقط؛ الصيدلية والمتجر
  /// العام نص عام (كان يظهر «التحضير في المطبخ» لطلب أقلام مثلاً)
  static (String, IconData) _prepStage(String storeCategory) {
    final c = storeCategory.toLowerCase();
    const foodWords = ['مطعم', 'مطاعم', 'وجب', 'كافي', 'مخبز', 'حلو', 'طعام', 'مأكول', 'مشروب'];
    if (foodWords.any(c.contains)) return ('التحضير في المطبخ', Icons.restaurant_rounded);
    if (c.contains('صيدلي') || c.contains('دواء')) return ('تحضير الطلب في الصيدلية', Icons.local_pharmacy_rounded);
    return ('تحضير الطلب في المتجر', Icons.inventory_2_rounded);
  }

  static List<(String, IconData)> _stagesFor(String storeCategory) {
    final s = List<(String, IconData)>.from(_stages);
    s[1] = _prepStage(storeCategory);
    return s;
  }

  int _computeStageIndex(Order o) {
    if (o.status == OrderStatus.cancelled) return -1;
    if (o.status == OrderStatus.delivered || o.stage == 'DELIVERED') return 5;
    if (o.stage == 'HEADING_TO_CLIENT' || o.stage == 'ARRIVED_CLIENT' || o.status == OrderStatus.inDelivery) return 4;
    if (o.stage == 'ARRIVED_STORE' || o.stage == 'PICKED_UP') return 3;
    if (o.stage == 'READY_FOR_PICKUP' || o.stage == 'HEADING_TO_STORE') return 2;
    if (o.stage == 'ACCEPTED' || o.stage == 'PREPARING' || o.status == OrderStatus.confirmed) return 1;
    return 0;
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    showA2ZToast(context, 'تم نسخ $label: $text', type: A2ZToastType.success);
  }

  /// أرقام واتساب: نزع كل ما ليس رقماً وإضافة مفتاح اليمن (967) للرقم المحلي التسعة أرقام
  String _waDigits(String phone) {
    var digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.length == 9 && digits.startsWith('7')) digits = '967$digits';
    return digits;
  }

  /// اتصال / واتساب الكابتن الحقيقي المعيَّن للطلب — يُفتح التطبيق الخارجي المناسب، دون أرقام وهمية
  Future<void> _contactRider(Order o, {required bool whatsapp}) async {
    User? rider;
    if (o.riderId != null) {
      try {
        rider = await context.read<AppState>().repo.user(o.riderId!);
      } catch (_) {
        rider = null;
      }
    }
    if (!mounted) return;
    final phone = rider?.phone.trim() ?? '';
    if (phone.isEmpty) {
      showA2ZToast(context, 'لم يُعيَّن كابتن بعد', type: A2ZToastType.error);
      return;
    }
    final uri = whatsapp ? Uri.parse('https://wa.me/${_waDigits(phone)}') : Uri(scheme: 'tel', path: phone);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) showA2ZToast(context, 'لا يوجد تطبيق لإتمام الاتصال', type: A2ZToastType.error);
    } catch (_) {
      if (mounted) showA2ZToast(context, 'لا يوجد تطبيق لإتمام الاتصال', type: A2ZToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return A2ZPageScaffold(
      appBar: A2ZAppBar(
        title: 'تتبع الطلب والتسليم',
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: A2ZSpace.sm),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: a2zToneColors(context, A2ZTone.primary).bg,
                borderRadius: BorderRadius.circular(A2ZRadius.md),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.location_on_rounded,
                color: a2zToneColors(context, A2ZTone.primary).fg,
                size: 22,
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.order(widget.orderId),
          app.repo.orderItems(widget.orderId),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const A2ZLoadingView(label: 'جارٍ تحميل تفاصيل الطلب…');
          }
          // إصلاح: الفشل كان يُبقي المؤشر دوّاماً بلا مخرج
          if (snap.hasError) {
            return A2ZErrorState(
              message: 'تعذر تحميل الطلب — تحقّق من الاتصال وحاول مجدداً',
              onRetry: () => context.read<AppState>().bump(),
            );
          }
          final rawOrder = snap.data![0];
          if (rawOrder == null || rawOrder is! Order) {
            return const A2ZEmptyState(
              icon: Icons.receipt_long_rounded,
              title: 'الطلب غير موجود أو تم حذفه',
              message: 'ربما حُذف الطلب أو لم يعد متاحاً في سجلّك',
            );
          }
          final o = rawOrder;
          final items = (snap.data![1] as List<OrderItem>?) ?? [];
          final currentStage = _computeStageIndex(o);

          return FutureBuilder<Store?>(
            future: app.repo.store(o.storeId),
            builder: (context, storeSnap) {
              final store = storeSnap.data;
              final storeName = store?.name ?? 'متجر المنصة';
              final storeCategory = store?.category ?? 'مطاعم';
              // تسمية مرحلة التحضير تتبع نشاط المتجر الحقيقي (لا «مطبخ» لمتجر غير مطعم)
              final stages = _stagesFor(store?.category ?? '');
              final bool isActive = o.status != OrderStatus.cancelled && o.status != OrderStatus.delivered;

              return ListView(
                padding: const EdgeInsets.fromLTRB(A2ZSpace.lg, A2ZSpace.md, A2ZSpace.lg, A2ZSpace.xxl),
                children: [
                  // بطاقة ترويسة المتجر والطلب
                  _buildStoreHeaderCard(o, storeName, storeCategory),
                  const SizedBox(height: A2ZSpace.md),

                  // مواقع المتجر والعميل والكابتن عند توفر GPS خادمي حديث
                  if (isActive) ...[
                    A2ZDeliveryMapView(
                      orderCode: o.orderCode,
                      storeName: storeName,
                      storeLat: store?.lat,
                      storeLng: store?.lng,
                      customerAddress: o.address,
                      customerLat: o.deliveryLat,
                      customerLng: o.deliveryLng,
                      driverLat: o.driverLat,
                      driverLng: o.driverLng,
                      driverLocationAt: o.driverLocationAt,
                      onCallDriver: () => _contactRider(o, whatsapp: false),
                    ),
                    const SizedBox(height: A2ZSpace.md),
                  ],

                  // كرت الرمز السري PIN للتسليم
                  if (isActive) ...[
                    _buildDeliveryPinCard(o, o.deliveryPin),
                    const SizedBox(height: A2ZSpace.md),
                  ],

                  // خط سير المراحل الست التفاعلي
                  _buildStagesTimeline(currentStage, o.status == OrderStatus.cancelled, stages),
                  const SizedBox(height: A2ZSpace.md),

                  // كرت كابتن التوصيل والتواصل
                  _buildDriverDispatchCard(o),
                  const SizedBox(height: A2ZSpace.md),

                  // قائمة تفاصيل ومحتويات الطلب
                  _buildOrderDetailsCard(o, items),
                  const SizedBox(height: A2ZSpace.md),

                  // تقييم الخدمة عند الاكتمال
                  if (o.status == OrderStatus.delivered) ...[
                    _buildRatingCard(o),
                    const SizedBox(height: A2ZSpace.md),
                  ],

                  const SizedBox(height: A2ZSpace.lg),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildStoreHeaderCard(Order o, String storeName, String storeCategory) {
    return A2ZCard(
      child: Row(
        children: [
          StoreMediaAvatar(category: storeCategory, name: storeName, size: 54, borderRadius: 16),
          const SizedBox(width: A2ZSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeName,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'طلب رقم: ${o.code}',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12,
                    color: A2Z.inkSoftOf(context),
                    fontWeight: FontWeight.w700,
                  ),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ),
          StatusChip(
            OrderStatus.labels[o.status] ?? o.status,
            tone: orderStatusTone(o.status),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryPinCard(Order o, String pin) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final ({Color fg, Color bg, Color border}) tone = a2zToneColors(context, A2ZTone.primary);
    return Container(
      padding: const EdgeInsets.all(A2ZSpace.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [tone.bg, cs.primaryContainer.withValues(alpha: 0.65)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(A2ZRadius.xl),
        border: Border.all(color: tone.border, width: 1.2),
        boxShadow: A2ZShadow.card(context),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.vpn_key_rounded, color: tone.fg, size: 20),
              const SizedBox(width: A2ZSpace.sm),
              Flexible(
                child: Text(
                  'رمز استلامك السري (Delivery PIN)',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: A2ZSpace.md),
          InkWell(
            onTap: () => _copy(pin, 'رمز الاستلام'),
            borderRadius: BorderRadius.circular(A2ZRadius.lg),
            child: Semantics(
              label: 'نسخ رمز الاستلام',
              button: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(A2ZRadius.lg),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.65), width: 1.5),
                  boxShadow: A2ZShadow.card(context),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pin.split('').join('   '),
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: cs.primary,
                        letterSpacing: 4,
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(width: A2ZSpace.md),
                    Icon(Icons.copy_rounded, size: 18, color: cs.primary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: A2ZSpace.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: tone.fg,
              side: BorderSide(color: tone.border),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => CustomerRollingPinQrSheet(orderCode: o.orderCode, initialPin: pin),
              );
            },
            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
            label: const Text('عرض رمز تأكيد الاستلام وQR', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          const SizedBox(height: A2ZSpace.sm),
          Text(
            'أعطِ هذا الرمز للكابتن فقط عند استلام طلبك يداً بيد للإفراج عن الضمان المالي',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: cs.onPrimaryContainer,
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStagesTimeline(int currentStage, bool isCancelled, List<(String, IconData)> stages) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);

    if (isCancelled) {
      final ({Color fg, Color bg, Color border}) danger = a2zToneColors(context, A2ZTone.danger);
      return Semantics(
        container: true,
        liveRegion: true,
        label: customerOrderTrackingStageSemanticsLabel(
          title: 'حالة الطلب',
          state: 'تم إلغاء هذا الطلب وإعادة المبلغ المحجوز بالكامل إلى محفظتك',
        ),
        child: ExcludeSemantics(
          child: Container(
        padding: const EdgeInsets.all(A2ZSpace.lg),
        decoration: BoxDecoration(
          color: danger.bg,
          borderRadius: BorderRadius.circular(A2ZRadius.xl),
          border: Border.all(color: danger.border),
        ),
        child: Row(
          children: [
            Icon(Icons.cancel_rounded, color: danger.fg, size: 26),
            const SizedBox(width: A2ZSpace.md),
            Expanded(
              child: Text(
                'تم إلغاء هذا الطلب وإعادة المبلغ المحجوز بالكامل إلى محفظتك.',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: danger.fg,
                ),
              ),
            ),
          ],
        ),
          ),
        ),
      );
    }

    return A2ZCard(
      padding: const EdgeInsets.all(A2ZSpace.lg),
      radius: A2ZRadius.xl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timeline_rounded, size: 18, color: cs.primary),
              const SizedBox(width: A2ZSpace.sm),
              Text(
                'مراحل التوصيل الحية',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: A2Z.inkOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: A2ZSpace.lg),
          ...List.generate(stages.length, (idx) {
            final stage = stages[idx];
            final isDone = idx < currentStage;
            final isCurrent = idx == currentStage;
            final isLast = idx == stages.length - 1;

            final Color circleColor = isDone
                ? t.success
                : isCurrent
                    ? cs.primary
                    : A2Z.softBgOf(context);
            final Color iconColor = isDone || isCurrent ? cs.surface : A2Z.ink3Of(context);
            final Color lineColor = isDone ? t.success : A2Z.lineOf(context);

            final stateLabel = isCurrent
                ? 'المرحلة الحالية'
                : isDone
                    ? 'مكتملة'
                    : 'لم تبدأ بعد';
            return Semantics(
              container: true,
              liveRegion: isCurrent,
              label: customerOrderTrackingStageSemanticsLabel(
                title: stage.$1,
                state: stateLabel,
              ),
              child: ExcludeSemantics(
                child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: circleColor,
                        shape: BoxShape.circle,
                        boxShadow: isCurrent
                            ? [
                                BoxShadow(
                                  color: cs.primary.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isDone ? Icons.check_rounded : stage.$2,
                        size: 19,
                        color: iconColor,
                      ),
                    ),
                    if (!isLast)
                      Container(
                        width: 2.5,
                        height: 28,
                        color: lineColor,
                      ),
                  ],
                ),
                const SizedBox(width: A2ZSpace.md),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      stage.$1,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: isCurrent ? 13 : 12,
                        fontWeight: isCurrent ? FontWeight.w900 : (isDone ? FontWeight.w700 : FontWeight.w500),
                        color: isCurrent
                            ? cs.primary
                            : (isDone ? A2Z.inkOf(context) : A2Z.ink3Of(context)),
                      ),
                    ),
                  ),
                ),
              ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDriverDispatchCard(Order o) {
    final ({Color fg, Color bg, Color border}) primary = a2zToneColors(context, A2ZTone.primary);
    final ({Color fg, Color bg, Color border}) success = a2zToneColors(context, A2ZTone.success);
    return A2ZCard(
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: primary.bg,
              borderRadius: BorderRadius.circular(A2ZRadius.lg),
              border: Border.all(color: primary.border),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.two_wheeler_rounded, color: primary.fg, size: 26),
          ),
          const SizedBox(width: A2ZSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'كابتن التوصيل',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  o.riderId != null ? 'كابتن معيَّن لهذا الطلب' : 'فريق أسطول A2Z المعتمد — لم يُعيَّن كابتن بعد',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11,
                    color: A2Z.inkSoftOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'اتصال بالكابتن',
            icon: Icon(Icons.phone_in_talk_rounded, color: primary.fg, size: 22),
            onPressed: () => _contactRider(o, whatsapp: false),
          ),
          IconButton(
            tooltip: 'واتساب الكابتن',
            icon: Icon(Icons.chat_bubble_outline_rounded, color: success.fg, size: 22),
            onPressed: () => _contactRider(o, whatsapp: true),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderDetailsCard(Order o, List<OrderItem> items) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return A2ZCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'محتويات وتفاصيل الطلب',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: A2ZSpace.md),
          ...items.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    ProductMediaImage(category: '', name: item.name, size: 40, borderRadius: 10),
                    const SizedBox(width: A2ZSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.name} × ${item.qty}',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          // v16.12: أمر الزبون على البند — «بالفين سمك»
                          if (item.note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'ملاحظة الزبون: ${item.note}',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: A2Z.ink3Of(context),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: A2ZSpace.sm),
                    Text(
                      Money.fmt(item.lineTotal, withSymbol: true, cur: o.currency),
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: A2Z.inkOf(context),
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                  ],
                ),
              )),
          Divider(height: 20, color: A2Z.lineOf(context)),
          _buildRow('أجرة التوصيل', Money.fmt(o.deliveryFee, withSymbol: true, cur: o.currency)),
          const SizedBox(height: 6),
          _buildRow(
            'الإجمالي النهائي',
            Money.fmt(o.grandTotal, withSymbol: true, cur: o.currency),
            bold: true,
            color: cs.primary,
          ),
          Divider(height: 20, color: A2Z.lineOf(context)),
          _buildRow('طريقة الدفع', o.isPrepaid ? 'محفظة (ضمان مالي)' : 'نقداً عند التسليم'),
          const SizedBox(height: 6),
          _buildRow('عنوان التوصيل', o.address),
          if (o.note.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildRow('الملاحظات', o.note),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(String label, String value, {bool bold = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 11.5,
            color: A2Z.inkSoftOf(context),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: A2ZSpace.sm),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: bold ? 14 : 12,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: color ?? A2Z.inkOf(context),
            ),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.start,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildRatingCard(Order o) {
    final rating = _selectedRating ?? o.clientRating?.toInt() ?? 5;

    return A2ZCard(
      child: Column(
        children: [
          Text(
            'تقييمك لتجربة التوصيل',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: A2ZSpace.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              5,
              (i) => IconButton(
                tooltip: 'تقييم ${i + 1} نجوم',
                onPressed: () {
                  setState(() => _selectedRating = i + 1);
                  context.read<AppState>().repo.rateOrder(o.id, i + 1);
                },
                icon: Icon(
                  i < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: A2Z.gold,
                  size: 32,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// الاسم المستعار لشاشة تتبع الطلب
typedef OrderTrackingScreen = CustomerOrderTrackingView;
