// ============================================================
// A2Z HORIZON — شاشة الأنشطة والتتبع المالي والعمليات الحية (مطابقة Next.js 1:1)
// activities-screen.tsx: ActivitiesScreen + JoinFlowSheet + TeamLoginSheet
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import 'customer_activities.dart';
import 'customer_order_tracking_view.dart';
import 'customer_receipt_modal_view.dart';

class CustomerActivitiesView extends StatefulWidget {
  final VoidCallback? onOpenMarket;
  const CustomerActivitiesView({super.key, this.onOpenMarket});

  @override
  State<CustomerActivitiesView> createState() => _CustomerActivitiesViewState();
}

class _CustomerActivitiesViewState extends State<CustomerActivitiesView> {
  String _activeFilter = 'ALL';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final hasMerchantAccess = app.availablePortals.contains('merchant') ||
        app.availablePortals.contains('pos') ||
        app.availablePortals.contains('driver');

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myJoinRequests(me.id, phone: me.phone),
          app.repo.orders(customerId: me.id, limit: 10),
          app.repo.entries(limit: 40),
        ]),
        builder: (context, snap) {
          final joinReqs = snap.hasData ? (snap.data![0] as List<JoinRequest>) : <JoinRequest>[];
          final orders = snap.hasData ? (snap.data![1] as List<Order>) : <Order>[];
          final entries = snap.hasData ? (snap.data![2] as List<JournalEntry>) : <JournalEntry>[];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              // ===== بطاقتان رئيسيتان (مطابقة Next.js 1:1 بأيقونات فلاتر أصلية) =====
              Row(
                children: [
                  Expanded(
                    child: _ActionCard(
                      icon: Icons.storefront_rounded,
                      title: 'انضم بنشاطك',
                      sub: 'سجّل متجرك وافتح نشاطك فوراً',
                      badge: 'خطوتان',
                      iconColor: const Color(0xFFD97706),
                      bgColor: const Color(0xFFFFFBEB),
                      borderColor: const Color(0xFFFDE68A),
                      onTap: () => _openJoinFlow(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ActionCard(
                      icon: Icons.badge_rounded,
                      title: 'دخول الفريق',
                      sub: 'كاشير • كابتن • مشرف',
                      badge: 'طاقم العمل',
                      iconColor: const Color(0xFF2563EB),
                      bgColor: const Color(0xFFEFF6FF),
                      borderColor: const Color(0xFFBFDBFE),
                      onTap: () => _openTeamSheet(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // ===== بطاقة دخول مزودي الخدمات (REQ العميل 28/11) — فريق التوصيل واللوجستيات =====
              _ServiceProvidersCard(
                onTap: () => _openServiceProvidersSheet(context),
              ),
              const SizedBox(height: 14),

              // الوصول المباشر للنشاط التجاري إن كانت له أدوار
              if (hasMerchantAccess) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: A2Z.okOf(context).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.verified_rounded, color: A2Z.okOf(context), size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'أنت مسجل بنشاط تجاري فعّال',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: A2Z.inkOf(context),
                              ),
                            ),
                            Text(
                              'المحفظة • المبيعات • التقارير',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 11,
                                color: A2Z.inkSoftOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () {
                          if (app.availablePortals.contains('merchant')) {
                            app.setPortal('merchant');
                          } else if (app.availablePortals.contains('pos')) {
                            app.setPortal('pos');
                          } else if (app.availablePortals.contains('driver')) {
                            app.setPortal('driver');
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: A2Z.okOf(context),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('دخول النشاط ←', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // ===== طلبات الانضمام التجاري الخاصة بي =====
              if (joinReqs.isNotEmpty) ...[
                _buildSectionHeader(
                  icon: Icons.assignment_outlined,
                  title: 'طلبات الانضمام التجاري',
                  sub: '${joinReqs.length} طلب — متابعة الاعتماد من الإدارة',
                ),
                ...joinReqs.map((r) => _buildJoinRequestCard(r)),
                const SizedBox(height: 16),
              ],

              // ===== طلباتي والتوصيل الحي =====
              _buildSectionHeader(
                icon: Icons.local_shipping_outlined,
                title: 'طلباتي والتوصيل',
                sub: orders.isEmpty ? 'لا توجد طلبات بعد' : '${orders.length} طلب — اضغط لتتبع خط السير',
                action: widget.onOpenMarket != null
                    ? TextButton.icon(
                        onPressed: widget.onOpenMarket,
                        icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                        label: const Text('تسوق الآن', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
                      )
                    : null,
              ),

              if (orders.isEmpty)
                _buildEmptyOrdersCard()
              else
                ...orders.map((o) => _buildOrderCard(context, o)),

              const SizedBox(height: 18),

              // ===== سجل القيود والعمليات الحية مع فلاتر =====
              _buildSectionHeader(
                icon: Icons.receipt_long_rounded,
                title: 'العمليات وسجل الحركات',
                sub: 'سجل كل حركاتك المالية',
              ),
              _buildFilterChips(),
              const SizedBox(height: 10),

              ..._filterEntries(entries).map((e) => _buildEntryTile(context, e)),

              const SizedBox(height: 16),

              // شريط الثقة المؤسسي — نص مختصر واضح للعميل
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.shield_outlined, color: Theme.of(context).colorScheme.primary, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'جميع العمليات موثقة بنظام قيد مزدوج — بدون فوائد أو إقراض.',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 11.5,
                          color: A2Z.inkSoftOf(context),
                          height: 1.55,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String sub,
    Widget? action,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    color: A2Z.inkOf(context),
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11,
                    color: A2Z.ink3Of(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _buildJoinRequestCard(JoinRequest req) {
    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    switch (req.status) {
      case 'APPROVED':
        statusColor = const Color(0xFF16A34A);
        statusLabel = 'معتمد — متجرك جاهز';
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'REJECTED':
        statusColor = const Color(0xFFDC2626);
        statusLabel = 'غير مكتمل';
        statusIcon = Icons.error_outline_rounded;
        break;
      default:
        statusColor = const Color(0xFFD97706);
        statusLabel = 'قيد المراجعة';
        statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  req.bizName,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: A2Z.inkOf(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        color: statusColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${req.activityType} • ${req.city} • هاتف: ${req.phone}',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11.5,
              color: A2Z.ink3Of(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          if (req.reviewNote != null && req.reviewNote!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Text(
                'ملاحظة الإدارة: ${req.reviewNote}',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 11,
                  color: A2Z.inkSoftOf(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (req.status == 'APPROVED') ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                final app = context.read<AppState>();
                if (app.availablePortals.contains('merchant')) {
                  app.setPortal('merchant');
                } else if (app.availablePortals.contains('pos')) {
                  app.setPortal('pos');
                } else {
                  toast(context, 'تُفتح بوابة النشاط بعد تفعيله من الإدارة — حدّث الصفحة لاحقاً', error: true);
                }
              },
              icon: const Icon(Icons.storefront_rounded, size: 16),
              label: const Text('دخول لوحة التاجر الآن', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ] else if (req.status == 'REJECTED') ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
                side: const BorderSide(color: Color(0xFFFCA5A5)),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => _openJoinFlow(context),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('إعادة تقديم الطلب', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            Dates.ago(req.createdAt),
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10,
              color: A2Z.ink3Of(context),
            ),
            textAlign: TextAlign.left,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyOrdersCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.shopping_bag_outlined, color: Theme.of(context).colorScheme.primary, size: 30),
          ),
          const SizedBox(height: 12),
          Text(
            'لا توجد طلبات تسوق حالياً',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w900,
              fontSize: 14.5,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'تصفح السوق واشترِ — ستظهر طلباتك هنا.',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11.5,
              color: A2Z.ink3Of(context),
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, Order o) {
    final app = context.read<AppState>();

    return FutureBuilder<List<dynamic>>(
      future: Future.wait([app.repo.store(o.storeId), app.repo.orderItems(o.id)]),
      builder: (context, snap) {
        final store = snap.hasData ? (snap.data![0] as Store) : null;
        final storeName = store?.name ?? '…';
        final storeCategory = store?.category ?? 'مطاعم';
        final items = snap.hasData ? (snap.data![1] as List<OrderItem>) : <OrderItem>[];

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CustomerOrderTrackingView(orderId: o.id)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  StoreMediaAvatar(category: storeCategory, name: storeName, size: 50, borderRadius: 14),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${o.code} • $storeName',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13.5,
                                  color: A2Z.inkOf(context),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            StatusChip(
                              OrderStatus.labels[o.status] ?? o.status,
                              tone: orderStatusTone(o.status),
                              small: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items.isEmpty ? 'تفاصيل الطلب' : items.map((i) => '${i.name} ×${i.qty}').join(' • '),
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11.5,
                            color: A2Z.ink3Of(context),
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              Money.fmt(o.total + o.deliveryFee, withSymbol: true),
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                                color: A2Z.inkOf(context),
                              ),
                              textDirection: TextDirection.ltr,
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Text(
                                  'تتبع المسار',
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontSize: 11,
                                    color: Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(Icons.arrow_back_ios_new, size: 10, color: Theme.of(context).colorScheme.primary),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterChips() {
    final filters = [
      ('ALL', 'الكل', Icons.all_inclusive_rounded),
      ('BANK', 'إيداع وسحب', Icons.account_balance_wallet_rounded),
      ('TRANSFER', 'تحويل وإهداء', Icons.swap_horiz_rounded),
      ('MARKET', 'مشتريات وسوق', Icons.shopping_bag_rounded),
      ('BILLS', 'سداد فواتير', Icons.receipt_long_rounded),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((f) {
          final isSelected = _activeFilter == f.$1;
          return Padding(
            padding: const EdgeInsets.only(left: 6),
            child: ChoiceChip(
              avatar: Icon(
                f.$3,
                size: 14,
                color: isSelected ? Colors.white : A2Z.ink3Of(context),
              ),
              label: Text(
                f.$2,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : A2Z.inkSoftOf(context),
                ),
              ),
              selected: isSelected,
              selectedColor: A2Z.primary,
              backgroundColor: A2Z.surfaceOf(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: isSelected ? A2Z.primary : A2Z.lineOf(context)),
              ),
              onSelected: (_) => setState(() => _activeFilter = f.$1),
            ),
          );
        }).toList(),
      ),
    );
  }

  List<JournalEntry> _filterEntries(List<JournalEntry> entries) {
    if (_activeFilter == 'ALL') return entries;
    return entries.where((e) {
      final code = e.code.toUpperCase();
      switch (_activeFilter) {
        case 'BANK':
          return code.contains('DEP') || code.contains('WTH');
        case 'TRANSFER':
          return code.contains('TRF') || code.contains('GIFT');
        case 'MARKET':
          return code.contains('ORD') || code.contains('PUR') || code.contains('BUY');
        case 'BILLS':
          return code.contains('BILL') || code.contains('SETTLE');
        default:
          return true;
      }
    }).toList();
  }

  Widget _buildEntryTile(BuildContext context, JournalEntry e) {
    final isDebit = e.code.contains('WTH') || e.code.contains('PUR') || e.code.contains('BILL');
    IconData icon;
    Color iconColor;

    if (e.code.contains('DEP')) {
      icon = Icons.add_circle_outline_rounded;
      iconColor = const Color(0xFF10B981);
    } else if (e.code.contains('WTH')) {
      icon = Icons.remove_circle_outline_rounded;
      iconColor = const Color(0xFFDC2626);
    } else if (e.code.contains('TRF') || e.code.contains('GIFT')) {
      icon = Icons.swap_horiz_rounded;
      iconColor = const Color(0xFF2563EB);
    } else if (e.code.contains('ORD') || e.code.contains('PUR')) {
      icon = Icons.shopping_bag_outlined;
      iconColor = const Color(0xFF7C3AED);
    } else {
      icon = Icons.receipt_long_rounded;
      iconColor = const Color(0xFFD97706);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: ListTile(
        onTap: () {
          showFinancialReceiptModal(
            context,
            entryCode: e.code,
            title: e.note.isNotEmpty ? e.note : 'حركة مالية موثقة',
            amountMinor: e.amount,
            currency: e.currency,
            opType: e.code,
            note: e.note,
            dateIso: e.createdAt,
            isDebit: isDebit,
          );
        },
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(
          e.note.isNotEmpty ? e.note : e.code,
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: A2Z.inkOf(context),
          ),
        ),
        subtitle: Text(
          '${e.code} • ${Dates.ago(e.createdAt)}',
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 10.5,
            color: A2Z.ink3Of(context),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'عرض الإيصال',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_back_ios_new, size: 11, color: A2Z.ink3Of(context)),
          ],
        ),
      ),
    );
  }

  void _openJoinFlow(BuildContext context) {
    JoinFlowSheet.show(context, onDone: () {
      setState(() {});
    });
  }

  void _openTeamSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const TeamLoginModal(),
    );
  }

  void _openServiceProvidersSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const ServiceProvidersLoginModal(),
    );
  }
}

/// بطاقة دخول مزودي الخدمات — فريق التوصيل واللوجستيات الخاص بالمنصة (REQ العميل)
class _ServiceProvidersCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ServiceProvidersCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE4E7EC)),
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
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.30)),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.local_shipping_rounded, color: Theme.of(context).colorScheme.primary, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'دخول مزودي الخدمات',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'فرق التوصيل والشحن — بوابة الكابتن',
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context), height: 1.4),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'لوجستيات',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.primary),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: A2Z.ink3Of(context)),
          ],
        ),
      ),
    );
  }
}

/// كرت إجراء رئيسي بأيقونة فلاتر أصلية
class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final String badge;
  final Color iconColor;
  final Color bgColor;
  final Color borderColor;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.sub,
    required this.badge,
    required this.iconColor,
    required this.bgColor,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: A2Z.lineOf(context)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: iconColor, size: 22),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      color: iconColor,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w900,
                fontSize: 14,
                color: A2Z.inkOf(context),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sub,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 10.5,
                color: A2Z.ink3Of(context),
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// الاسم المستعار لشاشة الأنشطة
typedef CustomerActivitiesScreen = CustomerActivitiesView;
