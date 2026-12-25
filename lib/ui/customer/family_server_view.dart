// ============================================================
// A2Z HORIZON — جيوب العائلة المتصلة (العميل — مسارات family الخادمية)
// المجموعات والدعوات وتغذية الأعضاء وطلبات السحب ثنائية الطرف + الموافقات.
// كل حركة مالية تمر بمعاينة موقعة قصيرة العمر (fund-review/withdrawal-review)
// ثم تنفيذ بنفس مفتاح Idempotency الذي أصدرته المعاينة.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

String _memberStatusAr(String s) => {
      'INVITED': 'مدعو',
      'ACTIVE': 'نشط',
      'DECLINED': 'مرفوض',
    }[s] ??
    s;

String _withdrawalStatusAr(String s) => {
      'PENDING': 'قيد المراجعة',
      'ACKNOWLEDGED': 'أُقرّ من العضو',
      'DECLINED': 'رفضه العضو',
      'CANCELLED': 'ألغاه رب الأسرة',
      'EXPIRED': 'منتهي',
    }[s] ??
    s;

class FamilyServerView extends StatefulWidget {
  const FamilyServerView({super.key});

  @override
  State<FamilyServerView> createState() => _FamilyServerViewState();
}

class _FamilyServerViewState extends State<FamilyServerView> {
  final api = ApiClient.instance;
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> groups = [], myPockets = [], inbox = [];
  Map<String, dynamic>? myWallet;
  Map<String, dynamic>? groupsRes;

  // مراقبة نتيجة عملية غير مؤكدة + تحديث دوري لطلبات السحب
  Timer? _watchTimer, _reqTimer;
  String? _watchKey;
  Map<String, dynamic>? _watchStatus;
  final Map<String, Map<String, dynamic>> _pendingRequests = {};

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
    _watchTimer?.cancel();
    _reqTimer?.cancel();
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
        final g = await CustomerFinApi.familyGroups();
        final wp = await CustomerFinApi.walletPockets();
        final inboxRes = await CustomerFinApi.familyWithdrawalInbox();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        setState(() {
          groupsRes = g;
          groups = serverRows(g['groups']);
          myWallet = wallet;
          myPockets = serverRows(wallet?['pockets']);
          inbox = serverRows(inboxRes['requests']);
          loading = false;
        });
        _startRequestPolling();
      });

  void _startRequestPolling() {
    _reqTimer?.cancel();
    _reqTimer = Timer.periodic(const Duration(seconds: 6), (_) => _refreshRequests());
    _refreshRequests();
  }

  Future<void> _refreshRequests() async {
    if (!mounted) return;
    try {
      final inboxRes = await CustomerFinApi.familyWithdrawalInbox();
      if (!mounted) return;
      setState(() => inbox = serverRows(inboxRes['requests']));
      final ids = inbox.map((r) => serverText(r, 'requestId')).toSet();
      setState(() => _pendingRequests.removeWhere((id, _) => ids.contains(id)));
    } catch (_) {
      // فشل صامت — المحاولة القادمة خلال ثوانٍ
    }
  }

  Future<void> _refreshRequest(String requestId) async {
    try {
      final st = await CustomerFinApi.familyWithdrawalStatus(requestId);
      if (mounted) setState(() => _pendingRequests[requestId] = st);
    } catch (_) {}
  }

  void _watchOp(String key) {
    setState(() {
      _watchKey = key;
      _watchStatus = null;
    });
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollWatch());
    _pollWatch();
  }

  Future<void> _pollWatch() async {
    if (_watchKey == null || _watchKey!.isEmpty || !mounted) return;
    try {
      final st = await CustomerFinApi.familyOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> createGroup(String name) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.familyCreateGroup(name, idempotencyKey: key);
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key); // مهلة/انقطاع — النتيجة غير مؤكدة
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> inviteMember({
    required String groupId,
    required String phone,
    String? relationship,
    String? reinviteMembershipId,
    String? expectedInvitedAt,
  }) =>
      run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.familyAddMember(
            groupId: groupId,
            phone: phone,
            relationship: relationship,
            reinviteMembershipId: reinviteMembershipId,
            expectedInvitedAt: expectedInvitedAt,
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> respond(String action, Map<String, dynamic> member, String groupId) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.familyRespond(
            action: action,
            groupId: groupId,
            membershipId: serverText(member, 'id'),
            expectedInvitedAt: serverText(member, 'invitedAt'),
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> respondWithdrawal(Map<String, dynamic> req, String decision) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.familyWithdrawalRespond(
            requestId: serverText(req, 'requestId'),
            decision: decision,
            expectedHash: serverText(req, 'requestHash'),
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'جيوب العائلة المتصلة',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'خدمة الأسرة تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'جيوب العائلة المتصلة',
        floatingActionButton: FloatingActionButton.extended(
          onPressed: busy ? null : _newGroupDialog,
          icon: const Icon(Icons.group_add_rounded),
          label: const Text('مجموعة جديدة', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.diversity_1_outlined), text: 'المجموعات'),
                Tab(icon: Icon(Icons.inbox_outlined), text: 'طلبات السحب'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(children: [_groupsTab(context), _requestsTab(context)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupsTab(BuildContext context) {
    final rates = groupsRes?['usdRates'];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (groupsRes != null)
          const ServerNotice(
            message: 'سحب الوصي غير متاح حالياً، والتغذية عبر الحدود أو بين العملات غير متاحة — '
                'الخدمة داخلية بنفس العملة والبلد فقط.',
            error: false,
          ),
        if (rates is Map && rates.isNotEmpty)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(title: 'مرجع الحدود بالدولار', icon: Icons.query_stats_outlined),
                const SizedBox(height: 6),
                for (final cur in rates.keys)
                  ServerInfoRow(
                      label: '$cur → USD', value: rates[cur]?.toString() ?? '—', icon: Icons.attach_money_outlined),
                const SizedBox(height: 4),
                if (serverText(groupsRes!, 'usdRatesPurpose').isNotEmpty)
                  Text('الغرض: ${serverText(groupsRes!, 'usdRatesPurpose')}',
                      style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              ],
            ),
          ),
        const ServerSectionHeader(
            title: 'مجموعاتي العائلية', icon: Icons.groups_2_outlined, subtitle: 'الأعضاء وحالات الموافقة وحدود التغذية الشهرية'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        for (final r in _pendingRequests.values) _requestCard(context, r, isOwnerList: true),
        if (groups.isEmpty && !loading)
          const ServerEmpty(
              title: 'لا توجد مجموعات عائلية بعد', sub: 'أنشئ مجموعة ثم ادعُ أفراداً مسجلين وموثقين', icon: Icons.groups_2_outlined),
        for (final g in groups) _groupCard(context, g),
        const SizedBox(height: 72),
      ],
    );
  }

  Widget _groupCard(BuildContext context, Map<String, dynamic> g) {
    final isHead = g['isHead'] == true;
    final members = serverRows(g['members']);
    return ServerCard(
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
                child: Icon(Icons.family_restroom_rounded, size: 19, color: A2Z.primaryOf(context)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(serverText(g, 'name'),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                    Text('رب الأسرة: ${serverText(g, 'headName')}',
                        style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
              if (isHead)
                IconButton(
                  tooltip: 'دعوة عضو',
                  onPressed: busy ? null : () => _inviteDialog(g),
                  icon: const Icon(Icons.person_add_alt_outlined),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (final m in members) _memberTile(context, g, m, isHead),
        ],
      ),
    );
  }

  Widget _memberTile(BuildContext context, Map<String, dynamic> g, Map<String, dynamic> m, bool isHead) {
    final status = serverText(m, 'status');
    final consent = m['consentVerified'] == true;
    final receiving = serverRows(m['receivingPockets']);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(A2ZRadius.md),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  serverText(m, 'fullName').isEmpty
                      ? 'عضو (بياناته غير معروضة قبل موافقته)'
                      : serverText(m, 'fullName'),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.inkOf(context))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status == 'ACTIVE'
                      ? A2Z.okSoftOf(context)
                      : status == 'INVITED'
                          ? A2Z.warnSoftOf(context)
                          : A2Z.badSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Text(_memberStatusAr(status),
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: status == 'ACTIVE' ? A2Z.okOf(context) : A2Z.inkOf(context))),
              ),
            ],
          ),
          if (serverText(m, 'relationship').isNotEmpty)
            ServerInfoRow(label: 'صلة القرابة', value: serverText(m, 'relationship'), icon: Icons.link_outlined),
          if (serverText(m, 'userId').isNotEmpty)
            ServerInfoRow(label: 'معرّف العضو', value: serverText(m, 'userId'), icon: Icons.badge_outlined),
          if (isHead && m['monthlyUsd'] != null)
            ServerInfoRow(
                label: 'التغذية الشهرية (USD)', value: serverMoney(m['monthlyUsd']), icon: Icons.timeline_outlined),
          if (m['dailyLimitUsd'] != null)
            ServerInfoRow(label: 'الحد اليومي (USD)', value: serverMoney(m['dailyLimitUsd']), icon: Icons.speed_outlined),
          if (m['monthlyLimitUsd'] != null)
            ServerInfoRow(
                label: 'الحد الشهري (USD)', value: serverMoney(m['monthlyLimitUsd']), icon: Icons.event_available_outlined),
          if (receiving.isNotEmpty)
            ServerInfoRow(
                label: 'جيوب الاستلام',
                value: receiving.map((p) => serverText(p, 'currency')).join('، '),
                icon: Icons.account_balance_wallet_outlined),
          if (status == 'ACTIVE')
            ServerInfoRow(
                label: 'موافقة العضو الموثقة',
                value: consent ? 'مثبتة' : 'غير مثبتة',
                valueColor: consent ? A2Z.okOf(context) : A2Z.warnOf(context)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (m['canRespond'] == true) ...[
                _miniAction(context, 'قبول الدعوة', Icons.check_circle_outline,
                    () => respond('accept-invite', m, serverText(g, 'id'))),
                _miniAction(
                    context, 'رفض الدعوة', Icons.cancel_outlined, () => respond('decline-invite', m, serverText(g, 'id'))),
              ],
              if (m['canConfirmMembership'] == true)
                _miniAction(context, 'تأكيد العضوية', Icons.verified_outlined,
                    () => respond('confirm-membership', m, serverText(g, 'id'))),
              if (m['canLeave'] == true)
                _miniAction(
                    context, 'مغادرة المجموعة', Icons.logout_outlined, () => respond('leave-group', m, serverText(g, 'id'))),
              if (m['fundingReviewAvailable'] == true)
                _miniAction(context, 'تغذية العضو', Icons.volunteer_activism_outlined,
                    () => _fundFlow(g, m, withdrawal: false)),
              if (isHead && consent && receiving.isNotEmpty)
                _miniAction(
                    context, 'طلب سحب من العضو', Icons.output_outlined, () => _fundFlow(g, m, withdrawal: true)),
              if (isHead && status == 'DECLINED')
                _miniAction(context, 'إعادة دعوة', Icons.replay_outlined, () => _reinviteDialog(g, m)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniAction(BuildContext context, String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: busy ? null : onTap,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(44, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
      ),
    );
  }

  Widget _requestsTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'طلبات السحب العائلية',
            icon: Icons.inbox_outlined,
            subtitle: 'إقرار العضو أو رفضه مطلوب — لا خصم ولا موافقة على السحب من أي طرف'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (inbox.isEmpty && _pendingRequests.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد طلبات سحب', icon: Icons.inbox_outlined),
        for (final r in inbox) _requestCard(context, r, isOwnerList: false),
        for (final r in _pendingRequests.values) _requestCard(context, r, isOwnerList: true),
        const SizedBox(height: 12),
        if (_watchKey != null) _opBanner(context),
      ],
    );
  }

  Widget _requestCard(BuildContext context, Map<String, dynamic> r, {required bool isOwnerList}) {
    final status = serverText(r, 'status');
    final canAck = r['canAcknowledge'] == true;
    final canDecline = r['canDecline'] == true;
    final canCancel = r['canCancel'] == true;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('طلب ${serverMoney(r['amount'])} ${serverText(r, 'currency')}',
                    style: TextStyle(
                        fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
              ),
              Text(_withdrawalStatusAr(status),
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: status == 'PENDING' ? A2Z.warnOf(context) : A2Z.ink3Of(context))),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'رقم الطلب', value: serverText(r, 'requestId'), icon: Icons.tag_outlined),
          ServerInfoRow(label: 'المجموعة', value: serverText(r, 'groupId'), icon: Icons.family_restroom_outlined),
          ServerInfoRow(label: 'جيب العضو', value: serverText(r, 'fromPocketId'), icon: Icons.south_west_outlined),
          ServerInfoRow(label: 'جيب رب الأسرة', value: serverText(r, 'toPocketId'), icon: Icons.north_east_outlined),
          ServerInfoRow(
              label: 'الصلاحية حتى', value: serverDate(serverText(r, 'expiresAt')), icon: Icons.schedule_outlined),
          ServerInfoRow(
              label: 'نطاق الطلب حالياً',
              value: r['scopeCurrent'] == true ? 'ساري' : 'تغيّر النطاق',
              valueColor: r['scopeCurrent'] == true ? A2Z.okOf(context) : A2Z.warnOf(context)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canAck)
                _miniAction(
                    context, 'إقرار الطلب', Icons.how_to_reg_outlined, () => respondWithdrawal(r, 'ACKNOWLEDGED')),
              if (canDecline)
                _miniAction(context, 'رفض الطلب', Icons.block_outlined, () => respondWithdrawal(r, 'DECLINED')),
              if (canCancel)
                _miniAction(context, 'إلغاء الطلب', Icons.cancel_outlined, () => respondWithdrawal(r, 'CANCELLED')),
              if (status == 'PENDING' && isOwnerList)
                _miniAction(
                    context, 'تحديث الحالة', Icons.refresh_outlined, () => _refreshRequest(serverText(r, 'requestId'))),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== الحوارات ====================

  Future<void> _newGroupDialog() async {
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مجموعة عائلية جديدة', style: TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(
          controller: nameCtrl,
          decoration: InputDecoration(
            labelText: 'اسم المجموعة (حتى 60 حرفاً)',
            prefixIcon: const Icon(Icons.groups_2_outlined),
            filled: true,
            fillColor: A2Z.softBgOf(ctx),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إنشاء', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok == true && name.isNotEmpty) await createGroup(name);
  }

  Future<void> _inviteDialog(Map<String, dynamic> g) async {
    final phoneCtrl = TextEditingController();
    String? relation;
    final res = await showDialog<Map<String, String?>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('دعوة عضو — ${serverText(g, 'name')}', style: const TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'رقم هاتف عضو مسجل موثق',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(ctx),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: relation,
                decoration: InputDecoration(
                  labelText: 'صلة القرابة (اختياري)',
                  prefixIcon: const Icon(Icons.family_restroom_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(ctx),
                ),
                items: [for (final r in kFamilyRelations) DropdownMenuItem(value: r, child: Text(r))],
                onChanged: (v) => setDialog(() => relation = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, {'phone': phoneCtrl.text.trim(), 'relation': relation}),
              child: const Text('دعوة', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
    final phone = res?['phone'];
    final relationValue = res?['relation'];
    phoneCtrl.dispose();
    if (res != null && (phone ?? '').isNotEmpty) {
      await inviteMember(groupId: serverText(g, 'id'), phone: phone!, relationship: relationValue);
    }
  }

  Future<void> _reinviteDialog(Map<String, dynamic> g, Map<String, dynamic> m) async {
    final phoneCtrl = TextEditingController();
    final phone = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة دعوة عضو مرفوض', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('سيُستخدم معرّف الدعوة السابقة ونسختها لفتح موافقة جديدة.',
                style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx))),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'رقم هاتف العضو نفسه',
                prefixIcon: const Icon(Icons.phone_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(ctx),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, phoneCtrl.text.trim()),
            child: const Text('إعادة الدعوة', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    phoneCtrl.dispose();
    if (phone != null && phone.isNotEmpty) {
      await inviteMember(
        groupId: serverText(g, 'id'),
        phone: phone,
        reinviteMembershipId: serverText(m, 'id'),
        expectedInvitedAt: serverText(m, 'invitedAt'),
      );
    }
  }

  /// مسار التغذية / طلب السحب: معاينة موقعة ثم تنفيذ بنفس مفتاحها.
  Future<void> _fundFlow(Map<String, dynamic> g, Map<String, dynamic> m, {required bool withdrawal}) async {
    final amountCtrl = TextEditingController();
    Map<String, dynamic>? review;
    String? flowError;
    bool flowBusy = false;
    String? headPocketSel, memberPocketSel;
    final receiving = serverRows(m['receivingPockets']);
    final memberCurrencies = receiving.map((p) => serverText(p, 'currency')).toSet();
    final commonCurrencies = memberCurrencies
        .where((c) => myPockets.any((p) => serverText(p, 'currency') == c))
        .toList();
    String currencySel = commonCurrencies.isEmpty ? '' : commonCurrencies.first;

    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          final headPocketChoices = {
            for (final p in myPockets.where((p) => serverText(p, 'currency') == currencySel))
              serverText(p, 'id'): 'جيبي · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
          };
          final memberPocketChoices = {
            for (final p in receiving.where((p) => serverText(p, 'currency') == currencySel))
              serverText(p, 'pocketId'): 'جيب العضو · ${serverText(p, 'currency')}',
          };
          return Padding(
            padding: EdgeInsets.only(
              left: 16, right: 16, top: 16,
              bottom: MediaQuery.of(sheet).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerSectionHeader(
                    title: withdrawal ? 'طلب سحب من عضو' : 'تغذية عضو عائلي',
                    icon: withdrawal ? Icons.output_outlined : Icons.volunteer_activism_outlined,
                    subtitle: withdrawal
                        ? 'طلب غير مُنفذ — يقرّه العضو أو يرفضه، ولا يُخصم رصيد أحد'
                        : 'تحويل داخلي بنفس العملة بعد معاينة موقعة قصيرة العمر',
                  ),
                  const SizedBox(height: 12),
                  if (commonCurrencies.isEmpty)
                    const ServerNotice(
                        message: 'لا توجد عملة مشتركة بين جيوبك النقدية وجيوب استلام العضو — لا يمكن المتابعة.'),
                  if (commonCurrencies.isNotEmpty) ...[
                    if (commonCurrencies.length > 1)
                      DropdownButtonFormField<String>(
                        initialValue: currencySel,
                        items: [for (final c in commonCurrencies) DropdownMenuItem(value: c, child: Text(c))],
                        decoration: InputDecoration(
                          labelText: 'العملة',
                          prefixIcon: const Icon(Icons.currency_exchange_outlined),
                          filled: true,
                          fillColor: A2Z.softBgOf(sheet),
                        ),
                        onChanged: (v) => setSheet(() {
                          currencySel = v ?? currencySel;
                          headPocketSel = null;
                          memberPocketSel = null;
                        }),
                      ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: headPocketChoices.containsKey(headPocketSel) ? headPocketSel : null,
                      items: [
                        for (final e in headPocketChoices.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                      ],
                      decoration: InputDecoration(
                        labelText: 'جيب رب الأسرة',
                        prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                        filled: true,
                        fillColor: A2Z.softBgOf(sheet),
                      ),
                      onChanged: (v) => setSheet(() => headPocketSel = v),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: memberPocketChoices.containsKey(memberPocketSel) ? memberPocketSel : null,
                      items: [
                        for (final e in memberPocketChoices.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                      ],
                      decoration: InputDecoration(
                        labelText: 'جيب العضو',
                        prefixIcon: const Icon(Icons.south_west_outlined),
                        filled: true,
                        fillColor: A2Z.softBgOf(sheet),
                      ),
                      onChanged: (v) => setSheet(() => memberPocketSel = v),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ',
                        prefixIcon: const Icon(Icons.attach_money_outlined),
                        filled: true,
                        fillColor: A2Z.softBgOf(sheet),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (flowError != null) ServerNotice(message: flowError!),
                    if (review != null) ...[
                      ServerCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ServerInfoRow(
                                label: 'المبلغ', value: '${serverMoney(review!['amount'])} ${serverText(review!, 'currency')}'),
                            ServerInfoRow(
                                label: 'الرصيد المتاح في جيبك',
                                value: '${serverMoney(review!['availableFrom'])} ${serverText(review!, 'currency')}'),
                            ServerInfoRow(
                                label: 'المكافئ بالدولار (حدود فقط)', value: serverMoney(review!['riskAmountUsd'])),
                            ServerInfoRow(
                                label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                            if (review!['requestAvailable'] == true)
                              const ServerNotice(
                                  message: 'طلب السحب غير منفَذ مالياً — يقرّه العضو خلال 15 دقيقة أو ينتهي.',
                                  error: false),
                          ],
                        ),
                      ),
                      ServerPrimaryButton(
                        label: withdrawal ? 'إنشاء طلب السحب' : 'تنفيذ التغذية الآن',
                        icon: withdrawal ? Icons.output_outlined : Icons.check_circle_outline,
                        onPressed: flowBusy
                            ? null
                            : () async {
                                setSheet(() {
                                  flowBusy = true;
                                  flowError = null;
                                });
                                try {
                                  final key = serverText(review!, 'idempotencyKey');
                                  final done = withdrawal
                                      ? await CustomerFinApi.familyWithdrawalRequest(
                                          groupId: serverText(g, 'id'),
                                          membershipId: serverText(m, 'id'),
                                          memberUserId: serverText(m, 'userId'),
                                          fromPocketId: memberPocketSel!,
                                          toPocketId: headPocketSel!,
                                          currency: currencySel,
                                          amount: serverText(review!, 'amount'),
                                          expectedInvitedAt: serverText(m, 'invitedAt'),
                                          reviewToken: serverText(review!, 'reviewToken'),
                                          idempotencyKey: key,
                                        )
                                      : await CustomerFinApi.familyFund(
                                          groupId: serverText(g, 'id'),
                                          membershipId: serverText(m, 'id'),
                                          memberUserId: serverText(m, 'userId'),
                                          fromPocketId: headPocketSel!,
                                          toPocketId: memberPocketSel!,
                                          currency: currencySel,
                                          amount: serverText(review!, 'amount'),
                                          expectedInvitedAt: serverText(m, 'invitedAt'),
                                          reviewToken: serverText(review!, 'reviewToken'),
                                          idempotencyKey: key,
                                        );
                                  Navigator.pop(sheet, {'key': key, 'res': done, 'withdrawal': withdrawal});
                                } catch (e) {
                                  setSheet(() => flowError = e.toString());
                                } finally {
                                  if (sheet.mounted) setSheet(() => flowBusy = false);
                                }
                              },
                      ),
                    ] else
                      ServerPrimaryButton(
                        label: 'معاينة ${withdrawal ? 'طلب السحب' : 'التغذية'}',
                        icon: Icons.fact_check_outlined,
                        onPressed: flowBusy
                            ? null
                            : () async {
                                setSheet(() {
                                  flowBusy = true;
                                  flowError = null;
                                });
                                try {
                                  if (headPocketSel == null || memberPocketSel == null) {
                                    throw 'اختر جيب رب الأسرة وجيب العضو';
                                  }
                                  if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
                                  final r = withdrawal
                                      ? await CustomerFinApi.familyWithdrawalReview(
                                          groupId: serverText(g, 'id'),
                                          membershipId: serverText(m, 'id'),
                                          memberUserId: serverText(m, 'userId'),
                                          fromPocketId: memberPocketSel!,
                                          toPocketId: headPocketSel!,
                                          currency: currencySel,
                                          amount: amountCtrl.text.trim(),
                                          expectedInvitedAt: serverText(m, 'invitedAt'),
                                        )
                                      : await CustomerFinApi.familyFundReview(
                                          groupId: serverText(g, 'id'),
                                          membershipId: serverText(m, 'id'),
                                          memberUserId: serverText(m, 'userId'),
                                          fromPocketId: headPocketSel!,
                                          toPocketId: memberPocketSel!,
                                          currency: currencySel,
                                          amount: amountCtrl.text.trim(),
                                          expectedInvitedAt: serverText(m, 'invitedAt'),
                                        );
                                  setSheet(() => review = r);
                                } catch (e) {
                                  setSheet(() => flowError = e.toString());
                                } finally {
                                  setSheet(() => flowBusy = false);
                                }
                              },
                      ),
                  ],
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: const Text('إغلاق', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    amountCtrl.dispose();
    if (res is Map<String, dynamic>) {
      _watchOp(res['key']?.toString() ?? '');
      if (res['withdrawal'] == true) {
        final created =
            res['res'] is Map ? Map<String, dynamic>.from(res['res'] as Map) : <String, dynamic>{};
        final requestId = serverText(created, 'requestId');
        if (requestId.isNotEmpty) {
          setState(() => _pendingRequests[requestId] = created);
          _refreshRequest(requestId);
        }
      }
      await load();
    }
  }

  Widget _opBanner(BuildContext context) {
    final st = _watchStatus;
    final found = st?['found'] == true;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_outlined, size: 18, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('مراقبة نتيجة العملية',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              IconButton(tooltip: 'تحديث', onPressed: _pollWatch, icon: const Icon(Icons.refresh_rounded)),
              IconButton(
                tooltip: 'إخفاء',
                onPressed: () {
                  _watchTimer?.cancel();
                  setState(() => _watchKey = null);
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          ServerInfoRow(label: 'مفتاح العملية', value: _watchKey ?? '—', icon: Icons.vpn_key_outlined),
          ServerInfoRow(
              label: 'الحالة',
              value: found ? 'وُجد الإيصال التاريخي' : 'قيد التحقق التلقائي…',
              valueColor: found ? A2Z.okOf(context) : A2Z.warnOf(context)),
          if (found) ServerInfoRow(label: 'العملية', value: serverText(st!, 'operation'), icon: Icons.swap_horiz_rounded),
        ],
      ),
    );
  }
}
