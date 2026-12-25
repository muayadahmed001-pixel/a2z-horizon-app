// ============================================================
// A2Z HORIZON — تشخيص العمليات ومراقبة المدفوعات والطلبات
// المصدر: GET /admin/idempotency-stats + POST /admin/expire-sweep
// + GET /admin/recent-entries + GET /admin/payments + GET /admin/orders
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminOpsDiagnosticsView extends StatefulWidget {
  const AdminOpsDiagnosticsView({super.key});

  @override
  State<AdminOpsDiagnosticsView> createState() => _AdminOpsDiagnosticsViewState();
}

class _AdminOpsDiagnosticsViewState extends State<AdminOpsDiagnosticsView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'تشخيص العمليات',
      body: Column(
        children: [
          Material(
            color: A2Z.surfaceOf(context),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12),
              tabs: const [
                Tab(icon: Icon(Icons.fingerprint_rounded, size: 15), text: 'منع التكرار والكنس'),
                Tab(icon: Icon(Icons.receipt_long_outlined, size: 15), text: 'آخر القيود'),
                Tab(icon: Icon(Icons.payments_outlined, size: 15), text: 'المدفوعات'),
                Tab(icon: Icon(Icons.shopping_bag_outlined, size: 15), text: 'الطلبات'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _IdempotencyTab(),
                _RecentEntriesTab(),
                _PaymentsTab(),
                _OrdersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب 1: إحصاءات منع التكرار + مكنسة انتهاء الصلاحيات
// ============================================================
class _IdempotencyTab extends StatefulWidget {
  const _IdempotencyTab();

  @override
  State<_IdempotencyTab> createState() => _IdempotencyTabState();
}

class _IdempotencyTabState extends State<_IdempotencyTab> {
  final api = AdminGovApi.instance;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  bool _sweeping = false;
  String? _sweepResult;
  String? _sweepError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final res = await api.idempotencyStats();
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sweep() async {
    if (_sweeping) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تشغيل مكنسة الصلاحيات؟', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('تحرر الحجوزات المنتهية الصلاحية وتُنهي عروض الصرف المتقادمة — عملية صيانة دورية.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('شغّل الكنس')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _sweeping = true;
      _sweepResult = null;
      _sweepError = null;
    });
    try {
      final res = await api.expireSweep();
      if (!mounted) return;
      setState(() => _sweepResult =
          'حُررت ${serverTextOf(res['reservationsReleased'])} حجزاً وانتهت ${serverTextOf(res['quotesExpired'])} عرضاً');
    } catch (e) {
      if (mounted) setState(() => _sweepError = e.toString());
    } finally {
      if (mounted) setState(() => _sweeping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return GovLoading('جارٍ جلب إحصاءات منع التكرار…');
    if (_error != null && _data == null) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    if (_data == null) return const SizedBox.shrink();
    final recent = serverRows(_data!['recent']);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          GovKpiGrid(cards: [
            GovKpiCard(
                label: 'إجمالي المفاتيح',
                value: serverTextOf(_data!['total']),
                icon: Icons.fingerprint_rounded,
                accent: A2Z.primaryOf(context)),
            GovKpiCard(
                label: 'مكتملة',
                value: serverTextOf(_data!['completed']),
                icon: Icons.done_all_outlined,
                accent: A2Z.okOf(context)),
            GovKpiCard(
                label: 'فاشلة',
                value: serverTextOf(_data!['failed']),
                icon: Icons.error_outline,
                accent: A2Z.destructiveOf(context)),
          ]),
          const SizedBox(height: 14),
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(title: 'مكنسة انتهاء الصلاحيات (expire-sweep)', icon: Icons.cleaning_services_outlined),
                const SizedBox(height: 8),
                ServerPrimaryButton(
                  label: _sweeping ? 'جارٍ الكنس…' : 'تشغيل المكنسة الآن',
                  icon: Icons.cleaning_services_outlined,
                  onPressed: _sweeping ? null : _sweep,
                ),
                if (_sweepResult != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _sweepResult!, error: false),
                ],
                if (_sweepError != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _sweepError!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const ServerSectionHeader(title: 'آخر 30 مفتاح عملية', icon: Icons.vpn_key_outlined),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            const ServerEmpty(title: 'لا مفاتيح مسجلة بعد', icon: Icons.vpn_key_outlined)
          else
            ...recent.map((r) => ServerCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(serverText(r, 'endpoint'),
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.inkOf(context))),
                          ),
                          GovStateChip(status: serverText(r, 'status')),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ServerInfoRow(label: 'المفتاح', value: serverText(r, 'key'), icon: Icons.vpn_key_rounded),
                      ServerInfoRow(label: 'التسجيل', value: serverDate(r['createdAt'])),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب 2: آخر القيود — GET /admin/recent-entries (30)
// ============================================================
class _RecentEntriesTab extends StatefulWidget {
  const _RecentEntriesTab();

  @override
  State<_RecentEntriesTab> createState() => _RecentEntriesTabState();
}

class _RecentEntriesTabState extends State<_RecentEntriesTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _entries = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _entries.isEmpty;
      _error = null;
    });
    try {
      final res = await api.recentEntries();
      if (!mounted) return;
      setState(() => _entries = serverRows(res['entries']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _entries.isEmpty) return GovLoading('جارٍ جلب آخر القيود…');
    if (_error != null && _entries.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _entries.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [ServerEmpty(title: 'لا قيود بعد', icon: Icons.receipt_outlined)],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 0),
              itemBuilder: (context, i) {
                final e = _entries[i];
                return ServerCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(serverText(e, 'operation'),
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primaryOf(context))),
                          ),
                          Text(serverText(e, 'entryNumber'),
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                        ],
                      ),
                      if (serverText(e, 'description').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(serverText(e, 'description'),
                              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4)),
                        ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        children: [
                          Text(
                            '${serverMoney(e['amountFrom'])} ${serverText(e, 'currencyFrom')} → ${serverMoney(e['amountTo'])} ${serverText(e, 'currencyTo')}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                          ),
                          if (serverBool(e['crossBorder']))
                            Text('عبر الدول',
                                style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w800)),
                          Text('${serverText(e, 'linesCount')} سطر',
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                          Text(serverDate(e['createdAt']),
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

// ============================================================
// تبويب 3: سجل المدفوعات — GET /admin/payments (50) بآلة الحالات
// ============================================================
class _PaymentsTab extends StatefulWidget {
  const _PaymentsTab();

  @override
  State<_PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<_PaymentsTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _payments = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _payments.isEmpty;
      _error = null;
    });
    try {
      final res = await api.payments();
      if (!mounted) return;
      setState(() => _payments = serverRows(res['payments']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _payments.isEmpty) return GovLoading('جارٍ جلب سجل المدفوعات…');
    if (_error != null && _payments.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _payments.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [ServerEmpty(title: 'لا مدفوعات مسجلة', icon: Icons.payments_outlined)],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              itemCount: _payments.length,
              separatorBuilder: (_, __) => const SizedBox(height: 0),
              itemBuilder: (context, i) {
                final p = _payments[i];
                return ServerCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(Icons.payments_outlined, size: 15, color: A2Z.primaryOf(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(serverText(p, 'paymentNumber'),
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
                          ),
                          GovStateChip(status: serverText(p, 'status')),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ServerInfoRow(
                          label: 'المبلغ',
                          value: '${serverMoney(p['amount'])} ${serverText(p, 'currency')}',
                          icon: Icons.paid_outlined),
                      ServerInfoRow(label: 'نوع العملية', value: serverText(p, 'operationType')),
                      if (serverText(p, 'orderRef').isNotEmpty)
                        ServerInfoRow(label: 'الطلب المرتبط', value: serverText(p, 'orderRef'), icon: Icons.receipt_long_outlined),
                      if (serverText(p, 'beneficiaryLabel').isNotEmpty)
                        ServerInfoRow(label: 'المستفيد', value: serverText(p, 'beneficiaryLabel')),
                      if (serverText(p, 'exchangeRate').isNotEmpty)
                        ServerInfoRow(
                            label: 'سعر الصرف المجمد',
                            value:
                                '${serverMoney(p['exchangeRate'])} → ${serverMoney(p['convertedAmount'])} ${serverText(p, 'convertedCurrency')}'),
                      if (serverText(p, 'journalEntryId').isNotEmpty)
                        ServerInfoRow(label: 'القيد', value: serverText(p, 'journalEntryId')),
                      if (serverText(p, 'failureReason').isNotEmpty)
                        ServerInfoRow(
                            label: 'سبب الفشل',
                            value: serverText(p, 'failureReason'),
                            valueColor: A2Z.destructiveOf(context)),
                      ServerInfoRow(label: 'الإنشاء', value: serverDate(p['createdAt'])),
                      if (p['capturedAt'] != null)
                        ServerInfoRow(label: 'التنفيذ', value: serverDate(p['capturedAt'])),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

// ============================================================
// تبويب 4: طلبات المنصة — GET /admin/orders?status=&take= (قراءة فقط)
// ============================================================
class _OrdersTab extends StatefulWidget {
  const _OrdersTab();

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _orders = [];
  String? _error;
  bool _loading = true;
  String _status = 'ALL';

  static const _statusChoices = {
    'ALL': 'كل الحالات',
    'PENDING': 'معلق',
    'CONFIRMED': 'مؤكد',
    'IN_DELIVERY': 'قيد التوصيل',
    'DELIVERED': 'مسلّم',
    'CANCELLED': 'ملغى',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _orders.isEmpty;
      _error = null;
    });
    try {
      final res = await api.orders(status: _status, take: 80);
      if (!mounted) return;
      setState(() => _orders = serverRows(res['orders']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _orders.isEmpty) return GovLoading('جارٍ جلب طلبات المنصة…');
    if (_error != null && _orders.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: DropdownButtonFormField<String>(
            initialValue: _status,
            isExpanded: true,
            items: _statusChoices.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) {
              setState(() => _status = v ?? 'ALL');
              _load();
            },
            decoration: InputDecoration(
              filled: true,
              fillColor: A2Z.softBgOf(context),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _orders.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: const [
                      ServerEmpty(title: 'لا طلبات بهذه الحالة', sub: 'اختر حالة أخرى أو حدّث', icon: Icons.shopping_bag_outlined),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: _orders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 0),
                    itemBuilder: (context, i) {
                      final o = _orders[i];
                      final store = serverMap(o['store']);
                      final customer = serverMap(o['customer']);
                      final driver = serverMap(o['driver']);
                      final items = serverRows(o['items']);
                      return ServerCard(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Icon(Icons.shopping_bag_outlined, size: 15, color: A2Z.primaryOf(context)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(serverText(o, 'orderNumber'),
                                      style: TextStyle(
                                          fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
                                ),
                                GovStateChip(status: serverText(o, 'status')),
                              ],
                            ),
                            const SizedBox(height: 5),
                            if (store != null)
                              ServerInfoRow(label: 'المتجر', value: '${serverText(store, 'name')} • ${serverText(store, 'city')}'),
                            if (customer != null)
                              ServerInfoRow(label: 'العميل', value: '${serverText(customer, 'fullName')} • ${serverText(customer, 'phone')}', icon: Icons.person_outline_rounded),
                            if (driver != null)
                              ServerInfoRow(label: 'الكابتن', value: serverText(driver, 'fullName'), icon: Icons.two_wheeler_outlined),
                            ServerInfoRow(
                                label: 'الإجمالي',
                                value: '${serverMoney(o['total'])} ${serverText(o, 'currency')}',
                                icon: Icons.paid_outlined),
                            ServerInfoRow(label: 'التوصيل', value: serverMoney(o['deliveryFee'])),
                            ServerInfoRow(label: 'العناصر', value: serverTextOf(o['itemsCount'])),
                            ServerInfoRow(label: 'الإنشاء', value: serverDate(o['createdAt'])),
                            if (o['deliveredAt'] != null)
                              ServerInfoRow(label: 'التسليم', value: serverDate(o['deliveredAt'])),
                            if (serverText(o, 'address').isNotEmpty)
                              ServerInfoRow(label: 'العنوان', value: serverText(o, 'address'), icon: Icons.place_outlined),
                            if (items.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  children: items
                                      .take(3)
                                      .map((it) => ServerInfoRow(
                                            label: serverText(it, 'productName'),
                                            value: '×${serverText(it, 'quantity')} = ${serverMoney(it['lineTotal'])}',
                                          ))
                                      .toList(),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
