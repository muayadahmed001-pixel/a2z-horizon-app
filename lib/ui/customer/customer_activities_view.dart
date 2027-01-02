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
import '../common/provider_reg_sheet.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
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

  /// مستقبل البيانات يُنشأ مرة واحدة ويُعاد إنشاؤه عند السحب للتحديث فقط —
  /// كان يُنشأ داخل build فيُعاد جلب 4 استعلامات + نداءا API (طلبات الانضمام
  /// وتسجيلات المزودين) عند كل setState أو notifyListeners من أي شاشة.
  Future<List<dynamic>>? _future;
  int? _lastUserId;

  Future<List<dynamic>> _fetch(AppState app, int uid) => Future.wait([
    app.fetchMyJoinRequests(),
    app.repo.orders(customerId: uid, limit: 10),
    app.repo.entries(actorId: uid, limit: 40),
    app.fetchMyProviderRegs(),
  ]);

  void _reload() {
    final app = context.read<AppState>();
    final uid = app.me?.id;
    if (uid == null) return;
    setState(() {
      _lastUserId = uid;
      _future = _fetch(app, uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Center(child: CircularProgressIndicator());
    }

    // أول بناء أو تغيّر المستخدم (دخول فريق) → جلب جديد
    if (_future == null || _lastUserId != me.id) {
      _lastUserId = me.id;
      _future = _fetch(app, me.id);
    }

    final hasMerchantAccess =
        app.availablePortals.contains('merchant') ||
        app.availablePortals.contains('pos') ||
        app.availablePortals.contains('driver') ||
        // v16.52: صاحب شبكة الواي فاي ومدير شركة التوصيل — بطاقة الدخول
        // تظهر لهما مثل التاجر بالضبط
        app.availablePortals.contains('network') ||
        app.availablePortals.contains('delivery');

    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          final joinReqs = snap.hasData
              ? (snap.data![0] as List<JoinRequest>)
              : <JoinRequest>[];
          final orders = snap.hasData
              ? (snap.data![1] as List<Order>)
              : <Order>[];
          final entries = snap.hasData
              ? (snap.data![2] as List<JournalEntry>)
              : <JournalEntry>[];
          final myRegs = snap.hasData && snap.data!.length > 3
              ? (snap.data![3] as List<ProviderReg>)
              : <ProviderReg>[];
          final loading =
              snap.connectionState == ConnectionState.waiting && !snap.hasData;

          // أثناء التحميل: هيكل قائمة بدل عرض «لا توجد طلبات» ومحتوى فارغ
          // (v16.46.3: كان دواراً — شكل الصفحة قوائم معروفة)
          if (loading) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 160, 16, 32),
              children: [
                // Semantics بلا مُنشئ ثابت (Flutter 3.35) — يتحقق منه analyze
                Semantics(
                  container: true,
                  label: 'جارٍ تحميل أنشطتك…',
                  excludeSemantics: true,
                  child: const A2ZSkeletonList(count: 4),
                ),
              ],
            );
          }

          // v16.46.3 (أداء): ListView.builder — الرأس والوسط والذيل عناصر ثابتة
          // العدد تُبنى مرة واحدة، أما بطاقات الطلبات وسجل القيود (قد تبلغ مئات)
          // فتُبنى حسب الشاشة فقط بدل بناء القائمة كلها دفعة واحدة.
          final List<JournalEntry> shownEntries = _filterEntries(entries);
          // (طلب العميل 02/01): آخر تسجيل لكل نوع مزود — حالة البطاقة ديناميكية
          ProviderReg? regOfKind(String kind) {
            ProviderReg? found;
            for (final r in myRegs) {
              if (r.kind == kind) found = r;
            }
            return found;
          }

          final myWifiReg = regOfKind(ProviderReg.kindWifi);
          final myDeliveryReg = regOfKind(ProviderReg.kindDelivery);
          final List<Widget> head = <Widget>[
            // حالة الخطأ مرئية مع إعادة محاولة (بدل قوائم فارغة صامتة)
            if (snap.hasError)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ErrorRetryCard(
                  label: 'تعذر تحميل البيانات',
                  onRetry: _reload,
                ),
              ),
            // ===== (طلب العميل 02/01) بطاقات الانضمام الأربع تتصدر الصفحة =====
            // كانت آخر الذيل بعد سجل الحركات — الآن قبل «طلباتي والتوصيل»
            // وبقية الأقسام، وسلوكها ديناميكي وفق أدوار المستخدم وتسجيلاته.
            // merge(v16.53.1): أبقينا ترتيب فرعنا وبنيته (ListView.builder وبطاقة دخول
            // ديناميكية تحلّ محل بطاقة «نشاط تجاري فعّال» أسفل الصفحة التي أبقاها main)،
            // ونقلنا منطق main v16.52: أصحاب لوحتي الشبكة/التوصيل يدخلون من البطاقة نفسها.
            Row(
              children: [
                Expanded(
                  child: _ActionCard(
                    icon: hasMerchantAccess
                        ? Icons.verified_rounded
                        : Icons.storefront_rounded,
                    title: hasMerchantAccess ? 'دخول نشاطك' : 'انضم بنشاطك',
                    sub: hasMerchantAccess
                        ? 'المحفظة • المبيعات • التقارير'
                        : 'سجّل متجرك وافتح نشاطك فوراً',
                    badge: hasMerchantAccess ? 'نشاط فعّال' : 'خطوتان',
                    iconColor: hasMerchantAccess
                        ? A2Z.okOf(context)
                        : A2Z.warnOf(context),
                    bgColor: hasMerchantAccess
                        ? A2Z.okSoftOf(context)
                        : A2Z.warnSoftOf(context),
                    borderColor: (hasMerchantAccess
                            ? A2Z.okOf(context)
                            : A2Z.warnOf(context))
                        .withValues(alpha: 0.35),
                    onTap: hasMerchantAccess
                        ? () {
                            if (app.availablePortals.contains('merchant')) {
                              app.setPortal('merchant');
                            } else if (app.availablePortals.contains('pos')) {
                              app.setPortal('pos');
                            } else if (app.availablePortals
                                .contains('driver')) {
                              app.setPortal('driver');
                            } else if (app.availablePortals
                                .contains('network')) {
                              // v16.52 (main): لوحة شبكة الواي فاي — مثل التاجر بالضبط
                              app.setPortal('network');
                            } else if (app.availablePortals
                                .contains('delivery')) {
                              // v16.52 (main): لوحة شركة التوصيل — مثل التاجر بالضبط
                              app.setPortal('delivery');
                            }
                          }
                        : () => _openJoinFlow(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionCard(
                    icon: Icons.badge_rounded,
                    title: 'دخول الفريق',
                    // v16.52 (main): فريق شركة التوصيل دخول مستقل — نُبقي تسمية main الأكمل
                    sub: 'كاشير • كابتن • مشرف • فريق شركة التوصيل',
                    badge: 'طاقم العمل',
                    iconColor: A2Z.primaryOf(context),
                    bgColor: A2Z.primaryOf(context).withValues(alpha: 0.10),
                    borderColor: A2Z.primaryOf(context).withValues(alpha: 0.30),
                    onTap: () => _openTeamSheet(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ===== الغرف — تسجيل مزودي الخدمة الذاتي (REQ العميل 29/11) =====
            // أصحاب شبكات الواي فاي يسجلون شبكاتهم بأنفسهم + شركات التوصيل تنضم كغرفة
            // (طلب العميل 02/01): الشارة تعكس آخر حالة تسجيل من الإدارة.
            _buildSectionHeader(
              icon: Icons.hub_outlined,
              title: 'الغرف — سجّل مزود خدمتك بنفسك',
              sub: 'شبكات واي فاي • شركات توصيل — الاعتماد من الإدارة',
            ),
            Row(
              children: [
                Expanded(
                  child: _ActionCard(
                    icon: Icons.wifi_rounded,
                    title: 'سجّل شبكة واي فاي',
                    sub: 'أضف شبكتك وباقاتها للعملاء',
                    badge: switch (myWifiReg?.status) {
                      'APPROVED' => 'معتمد ✓',
                      'PENDING' => 'قيد المراجعة',
                      'REJECTED' => 'مرفوض — أعد المحاولة',
                      _ => 'أصحاب الشبكات',
                    },
                    iconColor: switch (myWifiReg?.status) {
                      'APPROVED' => A2Z.okOf(context),
                      'REJECTED' => A2Z.destructiveOf(context),
                      'PENDING' || null => A2Z.infoOf(context),
                      _ => A2Z.infoOf(context),
                    },
                    bgColor: switch (myWifiReg?.status) {
                      'APPROVED' => A2Z.okSoftOf(context),
                      'REJECTED' => A2Z.destructiveOf(context).withValues(alpha: 0.10),
                      'PENDING' || null => A2Z.infoSoftOf(context),
                      _ => A2Z.infoSoftOf(context),
                    },
                    borderColor: switch (myWifiReg?.status) {
                      'APPROVED' => A2Z.okOf(context).withValues(alpha: 0.35),
                      'REJECTED' => A2Z.destructiveOf(context).withValues(alpha: 0.35),
                      'PENDING' || null => A2Z.infoOf(context).withValues(alpha: 0.35),
                      _ => A2Z.infoOf(context).withValues(alpha: 0.35),
                    },
                    onTap: () => ProviderRegSheet.show(
                      context,
                      kind: ProviderReg.kindWifi,
                      onDone: () => app.bump(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionCard(
                    icon: Icons.local_shipping_rounded,
                    title: 'سجّل غرفة توصيل',
                    sub: 'انضم كشركة توصيل للمنصة',
                    badge: switch (myDeliveryReg?.status) {
                      'APPROVED' => 'معتمد ✓',
                      'PENDING' => 'قيد المراجعة',
                      'REJECTED' => 'مرفوض — أعد المحاولة',
                      _ => 'شركات التوصيل',
                    },
                    iconColor: switch (myDeliveryReg?.status) {
                      'APPROVED' => A2Z.okOf(context),
                      'REJECTED' => A2Z.destructiveOf(context),
                      'PENDING' || null => A2Z.primaryOf(context),
                      _ => A2Z.primaryOf(context),
                    },
                    bgColor: switch (myDeliveryReg?.status) {
                      'APPROVED' => A2Z.okSoftOf(context),
                      'REJECTED' => A2Z.destructiveOf(context).withValues(alpha: 0.10),
                      'PENDING' || null => A2Z.primaryOf(context).withValues(alpha: 0.10),
                      _ => A2Z.primaryOf(context).withValues(alpha: 0.10),
                    },
                    borderColor: switch (myDeliveryReg?.status) {
                      'APPROVED' => A2Z.okOf(context).withValues(alpha: 0.35),
                      'REJECTED' => A2Z.destructiveOf(context).withValues(alpha: 0.35),
                      'PENDING' || null => A2Z.primaryOf(context).withValues(alpha: 0.30),
                      _ => A2Z.primaryOf(context).withValues(alpha: 0.30),
                    },
                    onTap: () => ProviderRegSheet.show(
                      context,
                      kind: ProviderReg.kindDelivery,
                      onDone: () => app.bump(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ===== طلباتي والتوصيل الحي =====
            _buildSectionHeader(
              icon: Icons.local_shipping_outlined,
              title: 'طلباتي والتوصيل',
              sub: orders.isEmpty
                  ? 'لا توجد طلبات بعد'
                  : '${orders.length} طلب — اضغط لتتبع خط السير',
              action: widget.onOpenMarket != null
                  ? TextButton.icon(
                      onPressed: widget.onOpenMarket,
                      icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                      label: const Text(
                        'تسوق الآن',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : null,
            ),
          ];
          final int ordersCount = orders.isEmpty ? 1 : orders.length;
          final List<Widget> middle = <Widget>[
            const SizedBox(height: 18),
            // ===== سجل القيود والعمليات الحية مع فلاتر =====
            _buildSectionHeader(
              icon: Icons.receipt_long_rounded,
              title: 'العمليات وسجل الحركات',
              sub: 'سجل كل حركاتك المالية',
            ),
            _buildFilterChips(),
            const SizedBox(height: 10),
          ];
          final List<Widget> tail = <Widget>[
            // حالة فارغة واضحة: بلا قيود أصلاً، أو الفلتر لا يطابق شيئاً —
            // كان القسم يظهر فارغاً تماماً تحت الفلاتر
            if (entries.isEmpty)
              _buildEmptyEntriesCard(
                'لا توجد حركات مالية بعد',
                'كل إيداع أو تحويل أو شراء يصدر قيداً موثقاً يظهر هنا.',
              )
            else if (shownEntries.isEmpty)
              _buildEmptyEntriesCard(
                'لا نتائج ضمن هذا التصنيف',
                'جرّب تصنيفاً آخر أو اختر «الكل» لعرض كل حركاتك.',
              ),

            const SizedBox(height: 18),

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

            // ===== تسجيلاتي من الغرف (شبكات واي فاي / غرف توصيل) =====
            if (myRegs.isNotEmpty) ...[
              _buildSectionHeader(
                icon: Icons.hub_outlined,
                title: 'تسجيلاتي كمزود خدمة',
                sub: '${myRegs.length} تسجيل — متابعة الاعتماد من الإدارة',
              ),
              ...myRegs.map((r) => _buildProviderRegCard(r)),
              const SizedBox(height: 16),
            ],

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
                  Icon(
                    Icons.shield_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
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
          ];
          final int headN = head.length;
          final int middleN = middle.length;
          final int entriesN = shownEntries.length;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: headN + ordersCount + middleN + entriesN + tail.length,
              itemBuilder: (context, i) {
                if (i < headN) return head[i];
                i -= headN;
                if (i < ordersCount) {
                  return orders.isEmpty
                      ? _buildEmptyOrdersCard()
                      : _buildOrderCard(context, orders[i]);
                }
                i -= ordersCount;
                if (i < middleN) return middle[i];
                i -= middleN;
                if (i < entriesN) {
                  return _buildEntryTile(context, shownEntries[i]);
                }
                i -= entriesN;
                return tail[i];
              },
            ),
          );
        },
      ),
    );
  }

  /// كرت تسجيل مزود خدمة (شبكة واي فاي / غرفة توصيل) — الحالة + ملاحظة الإدارة
  Widget _buildProviderRegCard(ProviderReg r) {
    final okColor = A2Z.okOf(context);
    final warnColor = A2Z.warnOf(context);
    final errColor = A2Z.destructiveOf(context);
    final (color, label, icon) = switch (r.status) {
      'APPROVED' => (okColor, 'معتمد', Icons.check_circle_rounded),
      'REJECTED' => (errColor, 'مرفوض', Icons.cancel_rounded),
      _ => (warnColor, 'قيد المراجعة', Icons.hourglass_top_rounded),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: (r.isWifi ? A2Z.infoOf(context) : A2Z.primaryOf(context))
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              r.isWifi ? Icons.wifi_rounded : Icons.local_shipping_rounded,
              color: r.isWifi ? A2Z.infoOf(context) : A2Z.primaryOf(context),
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.companyName,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${r.kindLabel} — ${r.city}${r.area != null && r.area!.isNotEmpty ? ' / ${r.area}' : ''}',
                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                ),
                if (r.reviewNote != null && r.reviewNote!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'ملاحظة الإدارة: ${r.reviewNote}',
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.4,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13, color: color),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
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
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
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
                    fontWeight: FontWeight.w600,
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
        statusColor = A2Z.okOf(context);
        statusLabel = 'معتمد — متجرك جاهز';
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'REJECTED':
        statusColor = A2Z.destructiveOf(context);
        statusLabel = 'غير مكتمل';
        statusIcon = Icons.error_outline_rounded;
        break;
      default:
        statusColor = A2Z.warnOf(context);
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
                    fontWeight: FontWeight.w600,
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
                        fontWeight: FontWeight.w600,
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
                backgroundColor: A2Z.okOf(context),
                foregroundColor: Theme.of(context).brightness == Brightness.dark
                    ? Colors.black
                    : Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                // نحدّث الصلاحيات من الخادم أولاً — قائمة البوابات قد تكون قديمة بعد الاعتماد مباشرة
                final app = context.read<AppState>();
                await app.refresh();
                if (!context.mounted) return;
                if (app.availablePortals.contains('merchant')) {
                  app.setPortal('merchant');
                } else if (app.availablePortals.contains('pos')) {
                  app.setPortal('pos');
                } else {
                  toast(
                    context,
                    'سيُفعَّل نشاطك التجاري خلال دقائق — اسحب للتحديث لاحقاً',
                    error: true,
                  );
                }
              },
              icon: const Icon(Icons.storefront_rounded, size: 16),
              label: const Text(
                'دخول لوحة التاجر الآن',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ] else if (req.status == 'REJECTED') ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: A2Z.destructiveOf(context),
                side: BorderSide(
                  color: A2Z.destructiveOf(context).withValues(alpha: 0.45),
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _openJoinFlow(context),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'إعادة تقديم الطلب',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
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

  Widget _buildEmptyEntriesCard(String title, String sub) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.receipt_long_outlined,
              color: Theme.of(context).colorScheme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sub,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11,
                    height: 1.45,
                    color: A2Z.ink3Of(context),
                  ),
                ),
              ],
            ),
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
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.shopping_bag_outlined,
              color: Theme.of(context).colorScheme.primary,
              size: 30,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'لا توجد طلبات تسوق حالياً',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w600,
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
      future: Future.wait([
        app.repo.store(o.storeId),
        app.repo.orderItems(o.id),
      ]),
      builder: (context, snap) {
        final store = snap.hasData ? (snap.data![0] as Store) : null;
        final storeName = store?.name ?? '…';
        final storeCategory = store?.category ?? 'مطاعم';
        final items = snap.hasData
            ? (snap.data![1] as List<OrderItem>)
            : <OrderItem>[];

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
            boxShadow: A2Z.shadowCardOf(context),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CustomerOrderTrackingView(orderId: o.id),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  StoreMediaAvatar(
                    category: storeCategory,
                    name: storeName,
                    size: 50,
                    borderRadius: 14,
                  ),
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
                                  fontWeight: FontWeight.w600,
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
                          items.isEmpty
                              ? 'تفاصيل الطلب'
                              : items
                                    .map((i) => '${i.name} ×${i.qty}')
                                    .join(' • '),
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
                              Money.fmt(
                                o.total + o.deliveryFee,
                                withSymbol: true,
                              ),
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w600,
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
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.arrow_forward_ios,
                                  size: 10,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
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

    final selected = filters.firstWhere((f) => f.$1 == _activeFilter);
    return DropdownButtonFormField<String>(
      key: ValueKey(_activeFilter),
      initialValue: _activeFilter,
      decoration: const InputDecoration(
        labelText: 'تصفية سجل الحركات',
        prefixIcon: Icon(Icons.filter_list_rounded),
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      icon: const Icon(Icons.expand_more_rounded),
      items: filters
          .map(
            (f) => DropdownMenuItem<String>(
              value: f.$1,
              child: Row(
                children: [
                  Icon(f.$3, size: 18),
                  const SizedBox(width: 10),
                  Text(f.$2),
                ],
              ),
            ),
          )
          .toList(),
      selectedItemBuilder: (context) => filters
          .map(
            (f) => Align(
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                children: [
                  Icon(selected.$3, size: 18),
                  const SizedBox(width: 10),
                  Text(selected.$2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value != null) setState(() => _activeFilter = value);
      },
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
          return code.contains('ORD') ||
              code.contains('PUR') ||
              code.contains('BUY');
        case 'BILLS':
          return code.contains('BILL') || code.contains('SETTLE');
        default:
          return true;
      }
    }).toList();
  }

  Widget _buildEntryTile(BuildContext context, JournalEntry e) {
    final isDebit =
        e.code.contains('WTH') ||
        e.code.contains('PUR') ||
        e.code.contains('BILL');
    IconData icon;
    Color iconColor;

    if (e.code.contains('DEP')) {
      icon = Icons.add_circle_outline_rounded;
      iconColor = A2Z.okOf(context);
    } else if (e.code.contains('WTH')) {
      icon = Icons.remove_circle_outline_rounded;
      iconColor = A2Z.destructiveOf(context);
    } else if (e.code.contains('TRF') || e.code.contains('GIFT')) {
      icon = Icons.swap_horiz_rounded;
      iconColor = A2Z.primaryOf(context);
    } else if (e.code.contains('ORD') || e.code.contains('PUR')) {
      icon = Icons.shopping_bag_outlined;
      iconColor = A2Z.infoOf(context);
    } else {
      icon = Icons.receipt_long_rounded;
      iconColor = A2Z.warnOf(context);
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
            fontWeight: FontWeight.w600,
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
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'عرض الإيصال',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_forward_ios, size: 11, color: A2Z.ink3Of(context)),
          ],
        ),
      ),
    );
  }

  void _openJoinFlow(BuildContext context) {
    JoinFlowSheet.show(
      context,
      onDone: () {
        // إعادة جلب حقيقية بعد تقديم الطلب — كان setState بلا إعادة جلب
        if (mounted) _reload();
      },
    );
  }

  // REQ العميل 29/11: الدخول للفريق يفتح بوابة الاختيار أولاً —
  // مربعان: فريق تابع للنشاط التجاري / فريق تابع للمنصة
  void _openTeamSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const TeamGateSheet(),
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
          boxShadow: A2Z.shadowCardOf(context),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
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
                      fontWeight: FontWeight.w600,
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
                fontWeight: FontWeight.w600,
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
