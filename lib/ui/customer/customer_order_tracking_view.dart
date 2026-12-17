// ============================================================
// A2Z HORIZON — شاشة تتبع الطلب ودورة حياة التوصيل الحية
// activities-screen.tsx: LiveTracker & OrderTrackingCard
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../common/geo_qr_views.dart';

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم نسخ $label: $text', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
        backgroundColor: const Color(0xFF0A1F44),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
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
      toast(context, 'لم يُعيَّن كابتن بعد', error: true);
      return;
    }
    final uri = whatsapp ? Uri.parse('https://wa.me/${_waDigits(phone)}') : Uri(scheme: 'tel', path: phone);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) toast(context, 'لا يوجد تطبيق لإتمام الاتصال', error: true);
    } catch (_) {
      if (mounted) toast(context, 'لا يوجد تطبيق لإتمام الاتصال', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            border: Border(bottom: BorderSide(color: A2Z.lineOf(context))),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  // زر الرجوع: تسمية وصول صريحة (كان بلا اسم في شجرة الدلالات)
                  Semantics(
                    label: 'رجوع',
                    button: true,
                    excludeSemantics: true,
                    child: InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(Icons.arrow_forward_ios, size: 16, color: A2Z.inkOf(context)),
                    ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'تتبع الطلب والتسليم',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.location_on_rounded, color: Color(0xFF2563EB), size: 22),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.order(widget.orderId),
          app.repo.orderItems(widget.orderId),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          // إصلاح: الفشل كان يُبقي المؤشر دوّاماً بلا مخرج
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل الطلب', onRetry: () => context.read<AppState>().bump());
          }
          final rawOrder = snap.data![0];
          if (rawOrder == null || rawOrder is! Order) {
            return const Center(child: Text('الطلب غير موجود أو تم حذفه'));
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

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // بطاقة ترويسة المتجر والطلب
                  _buildStoreHeaderCard(o, storeName, storeCategory),
                  const SizedBox(height: 14),

                  // خريطة التوصيل الحية التفاعلية (REQ: Map-Kit Parity)
                  if (o.status != OrderStatus.cancelled && o.status != OrderStatus.delivered) ...[
                    A2ZDeliveryMapView(
                      orderCode: 'ORD-${o.id}',
                      storeName: storeName,
                      customerAddress: o.address,
                      onCallDriver: () => _contactRider(o, whatsapp: false),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // كرت الرمز السري PIN للتسليم
                  if (o.status != OrderStatus.cancelled && o.status != OrderStatus.delivered) ...[
                    _buildDeliveryPinCard(o, o.deliveryPin),
                    const SizedBox(height: 14),
                  ],

                  // خط سير المراحل الست التفاعلي
                  _buildStagesTimeline(currentStage, o.status == OrderStatus.cancelled, stages),
                  const SizedBox(height: 14),

                  // كرت كابتن التوصيل والتواصل
                  _buildDriverDispatchCard(o),
                  const SizedBox(height: 14),

                  // قائمة تفاصيل ومحتويات الطلب
                  _buildOrderDetailsCard(o, items),
                  const SizedBox(height: 14),

                  // تقييم الخدمة عند الاكتمال
                  if (o.status == OrderStatus.delivered) ...[
                    _buildRatingCard(o),
                    const SizedBox(height: 14),
                  ],

                  const SizedBox(height: 20),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildStoreHeaderCard(Order o, String storeName, String storeCategory) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          StoreMediaAvatar(category: storeCategory, name: storeName, size: 54, borderRadius: 16),
          const SizedBox(width: 14),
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
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF93C5FD), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D4ED8).withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.vpn_key_rounded, color: Color(0xFF1D4ED8), size: 20),
              SizedBox(width: 8),
              Text(
                'رمز استلامك السري (Delivery PIN)',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1E3A8A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => _copy(pin, 'رمز الاستلام'),
            borderRadius: BorderRadius.circular(16),
            child: Semantics(
              label: 'نسخ رمز الاستلام',
              button: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF60A5FA), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pin.split('').join('   '),
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0D47A1),
                        letterSpacing: 4,
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(width: 14),
                    const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF1D4ED8)),
                ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF1D4ED8),
              side: const BorderSide(color: Color(0xFF3B82F6)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => CustomerRollingPinQrSheet(orderCode: 'ORD-${o.id}', initialPin: pin),
              );
            },
            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
            label: const Text('عرض رمز وكود QR الدوار', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          const SizedBox(height: 8),
          const Text(
            '🔒 أعطِ هذا الرمز للكابتن فقط عند استلام طلبك يداً بيد للإفراج عن الضمان المالي',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E40AF),
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStagesTimeline(int currentStage, bool isCancelled, List<(String, IconData)> stages) {
    if (isCancelled) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: const Row(
          children: [
            Icon(Icons.cancel_rounded, color: Color(0xFFDC2626), size: 26),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'تم إلغاء هذا الطلب وإعادة المبلغ المحجوز بالكامل إلى محفظتك.',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF991B1B),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'مراحل التوصيل الحية',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 16),
          ...List.generate(stages.length, (idx) {
            final stage = stages[idx];
            final isDone = idx < currentStage;
            final isCurrent = idx == currentStage;
            final isLast = idx == stages.length - 1;

            Color circleColor;
            Color iconColor;
            if (isDone) {
              circleColor = const Color(0xFF10B981);
              iconColor = Colors.white;
            } else if (isCurrent) {
              circleColor = const Color(0xFF2563EB);
              iconColor = Colors.white;
            } else {
              circleColor = const Color(0xFFE2E8F0);
              iconColor = const Color(0xFF94A3B8);
            }

            return Row(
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
                                  color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                )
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
                        color: isDone ? const Color(0xFF10B981) : const Color(0xFFE2E8F0),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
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
                            ? const Color(0xFF2563EB)
                            : (isDone ? A2Z.inkOf(context) : A2Z.ink3Of(context)),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDriverDispatchCard(Order o) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.two_wheeler_rounded, color: Color(0xFF2563EB), size: 26),
          ),
          const SizedBox(width: 14),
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
          Row(
            children: [
              IconButton(
                tooltip: 'اتصال بالكابتن',
                icon: const Icon(Icons.phone_in_talk_rounded, color: Color(0xFF2563EB), size: 22),
                onPressed: () => _contactRider(o, whatsapp: false),
              ),
              IconButton(
                tooltip: 'واتساب الكابتن',
                icon: const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFF10B981), size: 22),
                onPressed: () => _contactRider(o, whatsapp: true),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrderDetailsCard(Order o, List<OrderItem> items) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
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
          const SizedBox(height: 12),
          ...items.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    ProductMediaImage(category: '', name: item.name, size: 40, borderRadius: 10),
                    const SizedBox(width: 12),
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
                    Text(
                      Money.fmt(item.price * item.qty, withSymbol: true, cur: o.currency),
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
          const Divider(height: 20, color: Color(0xFFE2E8F0)),
          _buildRow('أجرة التوصيل', Money.fmt(o.deliveryFee, withSymbol: true, cur: o.currency)),
          const SizedBox(height: 6),
          _buildRow(
            'الإجمالي النهائي',
            Money.fmt(o.grandTotal, withSymbol: true, cur: o.currency),
            bold: true,
            color: A2Z.primary,
          ),
          const Divider(height: 20, color: Color(0xFFE2E8F0)),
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

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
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
          const SizedBox(height: 10),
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
                  color: Colors.amber,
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
