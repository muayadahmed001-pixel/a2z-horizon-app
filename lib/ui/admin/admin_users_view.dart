// ============================================================
// A2Z HORIZON — دليل المستخدمين الخادمي + تفاصيل حساب المستخدم
// المصدر: GET /admin/users (حد 500) + GET /admin/user-detail?id=
// البحث والفلترة في الواجهة كما يوصي الخادم.
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminUsersView extends StatefulWidget {
  const AdminUsersView({super.key});

  @override
  State<AdminUsersView> createState() => _AdminUsersViewState();
}

class _AdminUsersViewState extends State<AdminUsersView> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _users = [];
  String? _error;
  bool _loading = true;
  String _search = '';
  String _kycFilter = 'ALL';
  String _roleFilter = 'ALL';

  static const _kycChoices = {
    'ALL': 'كل حالات التوثيق',
    'VERIFIED': 'موثق',
    'SUBMITTED': 'مقدم للتوثيق',
    'PENDING': 'لم يقدم',
    'REJECTED': 'مرفوض',
  };
  static const _roleChoices = {
    'ALL': 'كل الأدوار',
    'CLIENT': 'عميل',
    'MERCHANT': 'تاجر',
    'AGENT': 'وكيل تغذية',
    'ADMIN': 'إدارة',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _users.isEmpty;
      _error = null;
    });
    try {
      final res = await api.users();
      if (!mounted) return;
      setState(() => _users = serverRows(res['users']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _search.trim().toLowerCase();
    return _users.where((u) {
      if (_kycFilter != 'ALL' && serverText(u, 'kycStatus') != _kycFilter) return false;
      if (_roleFilter != 'ALL' && serverText(u, 'role') != _roleFilter) return false;
      if (q.isEmpty) return true;
      return serverText(u, 'fullName').toLowerCase().contains(q) ||
          serverText(u, 'phone').contains(q) ||
          serverText(u, 'id').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'دليل المستخدمين الخادمي',
      actions: [
        IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load),
      ],
      body: Builder(builder: (context) {
        if (_loading && _users.isEmpty) return GovLoading('جارٍ جلب دليل المستخدمين…');
        if (_error != null && _users.isEmpty) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'بحث بالاسم أو الهاتف أو المعرف…',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _kycFilter,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      items: _kycChoices.entries
                          .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) => setState(() => _kycFilter = v ?? 'ALL'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _roleFilter,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      items: _roleChoices.entries
                          .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) => setState(() => _roleFilter = v ?? 'ALL'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text('المعروضون: ${_filtered.length} من ${_users.length}',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            Expanded(
              child: _filtered.isEmpty
                  ? const ServerEmpty(
                      title: 'لا نتائج مطابقة',
                      sub: 'غيّر البحث أو الفلاتر أو حدّث القائمة من الخادم',
                      icon: Icons.person_search_rounded,
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: _filtered.length,
                        itemBuilder: (context, i) {
                          final u = _filtered[i];
                          return ServerCard(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _openDetail(u),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 17,
                                        backgroundColor: A2Z.softBgOf(context),
                                        child: Text(
                                          serverText(u, 'fullName').trim().isEmpty
                                              ? '؟'
                                              : serverText(u, 'fullName').trim().substring(0, 1),
                                          style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.primaryOf(context)),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(serverText(u, 'fullName'),
                                                style: TextStyle(
                                                    fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                                            Text('${serverText(u, 'phone')} • ${serverText(u, 'countryCode')}',
                                                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          GovStateChip(status: serverText(u, 'kycStatus')),
                                          const SizedBox(height: 3),
                                          Text(serverText(u, 'role'),
                                              style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      }),
    );
  }

  void _openDetail(Map<String, dynamic> u) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _UserDetailPage(userId: serverText(u, 'id'), name: serverText(u, 'fullName'))));
  }
}

// ============================================================
// صفحة تفاصيل مستخدم — GET /admin/user-detail?id=
// ============================================================
class _UserDetailPage extends StatefulWidget {
  final String userId;
  final String name;
  const _UserDetailPage({required this.userId, required this.name});

  @override
  State<_UserDetailPage> createState() => _UserDetailPageState();
}

class _UserDetailPageState extends State<_UserDetailPage> {
  final api = AdminGovApi.instance;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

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
      final res = await api.userDetail(widget.userId);
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'تفاصيل ${widget.name}',
      actions: [IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load)],
      body: Builder(builder: (context) {
        if (_loading && _data == null) return GovLoading('جارٍ جلب ملف المستخدم…');
        if (_error != null && _data == null) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        if (_data == null) return const SizedBox.shrink();
        final user = serverMap(_data!['user']) ?? const <String, dynamic>{};
        final wallets = serverRows(_data!['wallets']);
        final entries = serverRows(_data!['entries']);
        final merchantRoles = serverRows(_data!['merchantRoles']);
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const GovOfflineNotice(),
              ServerCard(
                child: Column(
                  children: [
                    ServerInfoRow(label: 'الاسم', value: serverText(user, 'fullName'), icon: Icons.person_outline_rounded),
                    ServerInfoRow(label: 'الهاتف', value: serverText(user, 'phone'), icon: Icons.phone_iphone_rounded),
                    ServerInfoRow(label: 'الدولة', value: serverText(user, 'countryCode'), icon: Icons.flag_outlined),
                    ServerInfoRow(label: 'الدور', value: serverText(user, 'role'), icon: Icons.badge_outlined),
                    ServerInfoRow(label: 'عدد الطلبات', value: serverTextOf(_data!['ordersCount']), icon: Icons.receipt_long_outlined),
                    ServerInfoRow(label: 'التسجيل', value: serverDate(user['createdAt'])),
                    ServerInfoRow(label: 'مرجع مستند التوثيق', value: serverText(user, 'kycDocumentRef').isEmpty ? '—' : serverText(user, 'kycDocumentRef')),
                    if (serverText(user, 'kycRejectionReason').isNotEmpty)
                      ServerInfoRow(
                          label: 'سبب رفض التوثيق',
                          value: serverText(user, 'kycRejectionReason'),
                          valueColor: A2Z.destructiveOf(context)),
                    if (user['kycReviewedAt'] != null)
                      ServerInfoRow(label: 'آخر مراجعة توثيق', value: serverDate(user['kycReviewedAt'])),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('حالة التوثيق: ', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                  GovStateChip(status: serverText(user, 'kycStatus')),
                ],
              ),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'المحافظ والجيوب', icon: Icons.wallet_outlined),
              const SizedBox(height: 10),
              if (wallets.isEmpty)
                const ServerEmpty(title: 'لا محافظ لهذا المستخدم', icon: Icons.wallet_outlined)
              else
                ...wallets.map((w) {
                  final pockets = serverRows(w['pockets']);
                  return ServerCard(
                    child: Column(
                      children: [
                        ServerInfoRow(label: 'النوع', value: serverText(w, 'type'), icon: Icons.category_outlined),
                        if (serverText(w, 'merchantName').isNotEmpty)
                          ServerInfoRow(label: 'الاسم التجاري', value: serverText(w, 'merchantName'), icon: Icons.storefront_outlined),
                        ServerInfoRow(label: 'العملة', value: serverText(w, 'currency'), icon: Icons.attach_money_rounded),
                        if (serverText(w, 'city').isNotEmpty) ServerInfoRow(label: 'المدينة', value: serverText(w, 'city')),
                        const SizedBox(height: 6),
                        ...pockets.map((p) => ServerInfoRow(
                              label: 'جيب ${serverText(p, 'pocketNumber')}',
                              value:
                                  '${serverMoney(p['cashBalance'])} ${serverText(p, 'currency').isEmpty ? serverText(w, 'currency') : serverText(p, 'currency')}',
                              icon: Icons.paid_outlined,
                            )),
                        ...pockets.map((p) {
                          final gold = serverMoney(p['goldGrams']);
                          final silver = serverMoney(p['silverGrams']);
                          if (gold == '0' && silver == '0') return const SizedBox.shrink();
                          return ServerInfoRow(
                            label: 'معادن الجيب ${serverText(p, 'pocketNumber')}',
                            value: 'ذهب $gold غ • فضة $silver غ',
                            icon: Icons.auto_awesome_outlined,
                          );
                        }),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'أدوار تجارية', icon: Icons.business_center_outlined),
              const SizedBox(height: 10),
              if (merchantRoles.isEmpty)
                const ServerEmpty(title: 'لا أدوار تجارية', icon: Icons.business_center_outlined)
              else
                ...merchantRoles.map((m) => ServerCard(
                      child: ServerInfoRow(
                          label: serverText(m, 'role'),
                          value: '${serverText(m, 'merchantName')} • ${serverText(m, 'city')}',
                          icon: Icons.store_mall_directory_outlined),
                    )),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'آخر 5 قيود لهذا المستخدم', icon: Icons.receipt_outlined),
              const SizedBox(height: 10),
              if (entries.isEmpty)
                const ServerEmpty(title: 'لا قيود تخصه بعد', icon: Icons.receipt_outlined)
              else
                ...entries.map((e) => ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                  child: Text(serverText(e, 'operation'),
                                      style: TextStyle(
                                          fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primaryOf(context)))),
                              Text(serverText(e, 'entryNumber'),
                                  style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                            ],
                          ),
                          if (serverText(e, 'description').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(serverText(e, 'description'),
                                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)))),
                          const SizedBox(height: 4),
                          Text(
                            '${serverMoney(e['amountFrom'])} ${serverText(e, 'currencyFrom')} → ${serverMoney(e['amountTo'])} ${serverText(e, 'currencyTo')}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                          ),
                          Text(serverDate(e['createdAt']), style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                        ],
                      ),
                    )),
            ],
          ),
        );
      }),
    );
  }
}
