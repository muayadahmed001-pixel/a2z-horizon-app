// ============================================================
// A2Z HORIZON — إدارة الفروع الخادمية للتاجر
// تغطي: create-branch (إنشاء فرع تحت مركز قائم — ذري كامل) و
// create-hq (موقوف نهائياً: يمر عبر طلب انضمام موثق للإدارة)
// + عرض شجرتي من my-tree مع أرصدة الفروع.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import 'server_merchant_shared.dart';

class MerchantBranchesView extends StatefulWidget {
  const MerchantBranchesView({super.key});

  @override
  State<MerchantBranchesView> createState() => _MerchantBranchesViewState();
}

class _MerchantBranchesViewState extends State<MerchantBranchesView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  Map<String, dynamic>? tree;

  List<Map<String, dynamic>> get hqs => tree == null ? <Map<String, dynamic>>[] : serverRows(tree!['hqs']);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  Future<void> load() async {
    final res = await api.client.get('/merchant/my-tree');
    if (sessionValid) setState(() => tree = res);
  }

  Future<void> _createBranch(Map<String, dynamic> hq) async {
    final hqWalletId = serverText(hq, 'id');
    final countryCode = serverText(hq, 'country');
    final name = TextEditingController(), city = TextEditingController(), street = TextEditingController(), activity = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: Text('فرع جديد تحت ${serverText(hq, 'name')}', style: const TextStyle(fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الفرع *', prefixIcon: Icon(Icons.storefront_outlined))),
                const SizedBox(height: 8),
                TextField(controller: activity, decoration: const InputDecoration(labelText: 'النشاط * (مثال: مطاعم)', prefixIcon: Icon(Icons.category_outlined))),
                const SizedBox(height: 8),
                TextField(controller: city, decoration: const InputDecoration(labelText: 'المدينة (اختياري)', prefixIcon: Icon(Icons.location_city_outlined))),
                const SizedBox(height: 8),
                TextField(controller: street, decoration: const InputDecoration(labelText: 'الشارع (اختياري)', prefixIcon: Icon(Icons.streetview_outlined))),
                const SizedBox(height: 8),
                const Text(
                  'إسناد مدير صندوق للفرع الجديد يتطلب موافقة الموظف الموثقة — أنشئ الفرع بدونه ثم ادعُ الكاشير من شاشة الفريق.',
                  style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إنشاء الفرع', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final branchName = name.text.trim();
    final activityType = activity.text.trim();
    final cityText = city.text.trim().isEmpty ? null : city.text.trim();
    final streetText = street.text.trim().isEmpty ? null : street.text.trim();
    name.dispose();
    city.dispose();
    street.dispose();
    activity.dispose();
    if (ok != true || !mounted) return;
    if (branchName.isEmpty || activityType.isEmpty) {
      setState(() => error = 'الاسم والنشاط مطلوبان');
      return;
    }
    await run(() async {
      final key = MerchantApi.newKey();
      final res = await api.createBranch(
        hqWalletId: hqWalletId,
        activityType: activityType,
        countryCode: countryCode,
        city: cityText,
        street: streetText,
        branchName: branchName,
        idempotencyKey: key,
      );
      if (!mounted) return;
      await load();
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('تم إنشاء الفرع', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(label: 'محفظة الفرع', value: serverText(res, 'walletId'), icon: Icons.account_balance_wallet_rounded),
              ServerInfoRow(label: 'المتجر', value: serverText(res, 'storeId'), icon: Icons.storefront_outlined),
              ServerInfoRow(label: 'المركز', value: serverText(res, 'hqWalletId'), icon: Icons.business_rounded),
              ServerInfoRow(label: 'العملة', value: serverText(res, 'currency'), icon: Icons.attach_money_rounded),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('تم', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'الفروع والمراكز',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                ServerNotice(
                  message:
                      'فتح مركز تجاري جديد (create-hq) موقوف نهائياً على الخادم: يمر عبر طلب انضمام موثق يراجعه الإدارة — لا يمكن إنشاؤه مباشرة من التطبيق.',
                  error: false,
                ),
                const SizedBox(height: 12),
                if (hqs.isEmpty && !busy)
                  const ServerEmpty(
                    title: 'لا توجد مراكز تجارية لحسابك',
                    sub: 'المركز يُنشأ عبر طلب الانضمام الموثق — أما الفروع فتفتح من مركزك القائم',
                    icon: Icons.business_rounded,
                  ),
                ...hqs.map((hq) => _hqCard(hq)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _hqCard(Map<String, dynamic> hq) {
    final branches = serverRows(hq['branches']);
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(gradient: A2Z.royalBlueGradient, borderRadius: BorderRadius.circular(11)),
              child: const Icon(Icons.business_rounded, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(serverText(hq, 'name'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)))),
            StatusChip(serverText(hq, 'currency'), tone: 'info', small: true),
          ]),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'رصيد المركز', value: serverMoney(hq['balance']), valueColor: A2Z.goldDark, icon: Icons.account_balance_wallet_rounded),
          ServerInfoRow(label: 'المدينة', value: serverText(hq, 'city').isEmpty ? '—' : serverText(hq, 'city'), icon: Icons.location_city_outlined),
          ServerInfoRow(label: 'تغذية اليوم', value: serverMoney(hq['fedToday']), icon: Icons.water_drop_outlined),
          const SizedBox(height: 6),
          ServerSecondaryButton(
            label: 'إضافة فرع تحت هذا المركز',
            icon: Icons.add_business_rounded,
            onPressed: busy ? null : () => _createBranch(hq),
          ),
          if (branches.isNotEmpty) ...[
            const SizedBox(height: 10),
            const ServerSectionHeader(title: 'فروع المركز', icon: Icons.storefront_rounded),
            const SizedBox(height: 4),
            ...branches.map((b) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ServerCard(
                    margin: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(child: Text(serverText(b, 'name'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)))),
                          StatusChip('${b['storesCount'] ?? 0} متجر', tone: 'mute', small: true),
                        ]),
                        ServerInfoRow(label: 'النشاط', value: serverText(b, 'activity'), icon: Icons.category_outlined),
                        ServerInfoRow(label: 'الرصيد', value: serverMoney(b['balance']), icon: Icons.account_balance_wallet_outlined),
                        ServerInfoRow(label: 'الفريق', value: '${(b['staff'] as List?)?.length ?? 0} أعضاء', icon: Icons.groups_rounded),
                      ],
                    ),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}
