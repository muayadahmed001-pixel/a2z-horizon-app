// ============================================================
// A2Z HORIZON — مركز فواتير الخدمات (العميل — مسارات bills الخادمية)
// مزودو الخدمة + سجل فواتيري + حساباتي المفضلة.
// السداد غير متاح تشغيلياً (PROVIDER_SETTLEMENT_NOT_VERIFIED) — يُعرض
// العقد الحقيقي من الخادم دون أي محاكاة دفع.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

/// قائمة منسدلة بنمط A2Z (نفس نمط serverSelect في السوق المتصل).
DropdownButtonFormField<String> _finSelect(
  BuildContext context, {
  required String label,
  required IconData icon,
  String? value,
  required Map<String, String> choices,
  ValueChanged<String?>? onChanged,
}) {
  return DropdownButtonFormField<String>(
    key: ValueKey('$label-$value'),
    initialValue: choices.containsKey(value) ? value : null,
    isExpanded: true,
    borderRadius: BorderRadius.circular(14),
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: A2Z.softBgOf(context),
    ),
    items: [
      for (final e in choices.entries)
        DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
    ],
    onChanged: onChanged,
  );
}

/// نوع خدمة المزود بالعربية — القيم الموثقة في مخطط الخادم.
String _serviceTypeAr(String s) => {
      'electricity': 'كهرباء',
      'water': 'مياه',
      'internet': 'إنترنت',
      'telecom': 'اتصالات',
      'gas': 'غاز',
    }[s] ??
    s;

/// حالة تسوية الفاتورة مع المزود — القيمة الموثقة في عقد الخادم.
String _billStatusAr(String s) =>
    s == 'PROVIDER_SETTLEMENT_NOT_VERIFIED' ? 'بانتظار توثيق التسوية مع المزود' : s;

class BillsHubView extends StatefulWidget {
  const BillsHubView({super.key});

  @override
  State<BillsHubView> createState() => _BillsHubViewState();
}

class _BillsHubViewState extends State<BillsHubView> {
  final api = ApiClient.instance;
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> providers = [], bills = [], favorites = [];
  Map<String, dynamic>? contract;

  // شكل إضافة مفضلة
  String? providerSel;
  final accountCtrl = TextEditingController();
  final labelCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AppState>().hasServerSession) load();
      if (mounted && !context.read<AppState>().hasServerSession) setState(() => loading = false);
    });
  }

  @override
  void dispose() {
    accountCtrl.dispose();
    labelCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() body) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await body();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() => run(() async {
        final p = await CustomerFinApi.billProviders();
        final b = await CustomerFinApi.myBills();
        final f = await CustomerFinApi.billFavorites();
        if (!mounted) return;
        setState(() {
          contract = p;
          providers = serverRows(p['providers']);
          bills = serverRows(b['bills']);
          favorites = serverRows(f['favorites']);
          loading = false;
        });
      });

  Future<void> addFavorite() => run(() async {
        if (providerSel == null) throw 'اختر المزود أولاً';
        if (accountCtrl.text.trim().isEmpty) throw 'أدخل رقم الحساب لدى المزود';
        final res = await CustomerFinApi.billFavAdd(
          providerId: providerSel!,
          accountNumber: accountCtrl.text.trim(),
          label: labelCtrl.text.trim(),
        );
        if (!mounted) return;
        setState(() {
          favorites = [Map<String, dynamic>.from(res['favorite'] ?? {}), ...favorites];
          accountCtrl.clear();
          labelCtrl.clear();
        });
      });

  Future<void> removeFavorite(String id) => run(() async {
        await CustomerFinApi.billFavRemove(id);
        if (!mounted) return;
        setState(() => favorites = favorites.where((f) => serverText(f, 'id') != id).toList());
      });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'فواتير الخدمات',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'شاشة الفواتير تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 3,
      child: ServerPage(
        title: 'فواتير الخدمات',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.local_fire_department_outlined), text: 'مزودو الخدمة'),
                Tab(icon: Icon(Icons.receipt_long_outlined), text: 'فواتيري'),
                Tab(icon: Icon(Icons.star_outline), text: 'المفضلة'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(
                        children: [
                          _providersTab(context),
                          _billsTab(context),
                          _favoritesTab(context),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contractNotice() {
    if (contract == null) return const SizedBox.shrink();
    final reason = serverText(contract!, 'reason');
    final reasonText = reason.isEmpty ? '' : ' السبب: $reason —';
    return ServerNotice(
      message: 'تنفيذ السداد غير متاح حالياً.$reasonText'
          ' لن يُخصم أي رصيد حتى التحقق من الربط والتسوية مع المزود.',
      error: false,
    );
  }

  Widget _providersTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _contractNotice(),
        const ServerSectionHeader(
            title: 'مزودو الخدمة المتاحون', icon: Icons.domain_outlined,
            subtitle: 'دليل المزودين النشطين وحساب استخدامك لكل مزود'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (providers.isEmpty && !loading) const ServerEmpty(
            title: 'لا يوجد مزودو خدمة نشطون حالياً', icon: Icons.domain_outlined),
        for (final p in providers)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.account_balance_outlined, size: 19, color: A2Z.primaryOf(context)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(serverText(p, 'name'),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ServerInfoRow(label: 'نوع الخدمة', value: _serviceTypeAr(serverText(p, 'serviceType')), icon: Icons.category_outlined),
                ServerInfoRow(label: 'الدولة', value: serverText(p, 'countryCode'), icon: Icons.public_outlined),
                ServerInfoRow(label: 'العملة', value: serverText(p, 'currency'), icon: Icons.currency_exchange_outlined),
                ServerInfoRow(
                    label: 'عدد فواتيري لدى المزود', value: serverText(p, 'myUsage'), icon: Icons.receipt_outlined),
              ],
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _billsTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _contractNotice(),
        const ServerSectionHeader(
            title: 'سجل فواتيري', icon: Icons.receipt_long_outlined,
            subtitle: 'آخر 50 فاتورة مسجلة داخلياً — تسوية المزود غير متحققة'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (bills.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد فواتير مسجلة بعد', icon: Icons.receipt_long_outlined),
        for (final b in bills)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('${serverText(b, 'provider')} · ${_serviceTypeAr(serverText(b, 'serviceType'))}',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                    ),
                    Text('${serverMoney(b['amount'])} ${serverText(b, 'currency')}',
                        style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.goldDark)),
                  ],
                ),
                const SizedBox(height: 8),
                ServerInfoRow(label: 'رقم الحساب', value: serverText(b, 'accountNumber'), icon: Icons.tag_outlined),
                ServerInfoRow(label: 'التاريخ', value: serverDate(serverText(b, 'createdAt')), icon: Icons.schedule_outlined),
                ServerInfoRow(
                    label: 'حالة تسوية المزود',
                    value: _billStatusAr(serverText(b, 'status')),
                    valueColor: A2Z.warnOf(context)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _favoritesTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'حساباتي المفضلة', icon: Icons.star_outline,
            subtitle: 'أضف حسابات المزود التي تسدد عليها لتصل إليها بسرعة'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _finSelect(
                context,
                label: 'اختر المزود',
                icon: Icons.domain_outlined,
                value: providerSel,
                choices: {for (final p in providers) serverText(p, 'id'): serverText(p, 'name')},
                onChanged: busy ? null : (v) => setState(() => providerSel = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: accountCtrl,
                enabled: !busy,
                decoration: InputDecoration(
                  labelText: 'رقم الحساب لدى المزود',
                  prefixIcon: const Icon(Icons.tag_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: labelCtrl,
                enabled: !busy,
                decoration: InputDecoration(
                  labelText: 'اسم مختصر (اختياري)',
                  prefixIcon: const Icon(Icons.label_outline),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
              ),
              const SizedBox(height: 12),
              ServerPrimaryButton(
                label: 'إضافة إلى المفضلة',
                icon: Icons.star_rounded,
                onPressed: busy ? null : addFavorite,
              ),
            ],
          ),
        ),
        if (favorites.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد حسابات مفضلة بعد', icon: Icons.star_outline),
        for (final f in favorites)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: Text(
                            '${serverText(f, 'providerName')}${serverText(f, 'label').isEmpty ? '' : ' · ${serverText(f, 'label')}'}',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                    IconButton(
                      tooltip: 'حذف من المفضلة',
                      onPressed: busy ? null : () => removeFavorite(serverText(f, 'id')),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
                ServerInfoRow(label: 'رقم الحساب', value: serverText(f, 'accountNumber'), icon: Icons.tag_outlined),
                ServerInfoRow(label: 'نوع الخدمة', value: _serviceTypeAr(serverText(f, 'serviceType')), icon: Icons.category_outlined),
                ServerInfoRow(label: 'العملة', value: serverText(f, 'currency'), icon: Icons.currency_exchange_outlined),
              ],
            ),
          ),
      ],
    );
  }

}
