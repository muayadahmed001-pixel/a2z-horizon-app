// ============================================================
// A2Z HORIZON — إدارة فريق التاجر الخادمية
// تغطي: staff-team / staff-invitations / staff-invite /
// staff-invitation-respond / staff-invitation-cancel /
// staff-invitation-status / staff-grant-review /
// staff-revocation-review / remove-staff / staff-revocation-status
// — الدعوات الموثقة القابلة للإعادة والسحب بإقرار صريح.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import '../customer/server_market_view.dart' show serverSelect;
import 'server_merchant_shared.dart';

const _roleLabels = {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'};

String _invitationStatusLabel(String s) => const {
      'INVITED': 'بانتظار رد الموظف',
      'ACCEPTED': 'مقبولة',
      'DECLINED': 'مرفوضة',
      'CANCELLED': 'ملغاة',
      'REVOKED': 'مسحوبة',
      'EXPIRED': 'منتهية',
    }[s] ??
    s;

class ServerStaffView extends StatefulWidget {
  const ServerStaffView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<ServerStaffView> createState() => _ServerStaffViewState();
}

class _ServerStaffViewState extends State<ServerStaffView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  String tab = 'team'; // team | mine

  Map<String, dynamic>? teamRes, mineRes;
  String? opKey;
  String? opStatusKind; // invitation | revocation

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  List<Map<String, dynamic>> get members => teamRes == null ? <Map<String, dynamic>>[] : serverRows(teamRes!['members']);
  List<Map<String, dynamic>> get teamInvitations => teamRes == null ? <Map<String, dynamic>>[] : serverRows(teamRes!['invitations']);
  List<Map<String, dynamic>> get myInvitations => mineRes == null ? <Map<String, dynamic>>[] : serverRows(mineRes!['invitations']);

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    await fetchTab();
  }

  Future<void> fetchTab() async {
    if (tab == 'team' && store != null) {
      try {
        final res = await api.staffTeam(store!.branchWalletId);
        if (sessionValid) setState(() => teamRes = res);
        return;
      } catch (e) {
        // مالك المركز فقط — الموظف يرى دعواته
        if (sessionValid) setState(() => error = serverError(e));
      }
    }
    final mine = await api.staffInvitations();
    if (sessionValid) setState(() => mineRes = mine);
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      teamRes = null;
      mineRes = null;
      opKey = null;
    });
    await run(fetchTab);
  }

  // ================== دعوة موظف ==================
  Future<void> _invite() async {
    if (store == null || teamRes == null) return;
    final input = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _InviteForm(),
    );
    if (input == null || !mounted) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.staffInvite(
        branchWalletId: store!.branchWalletId,
        phone: input['phone'] as String,
        role: input['role'] as String,
        expectedRevision: input['expectedRevision'] as int,
        invitationId: input['invitationId'] as String?,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opStatusKind = 'invitation';
      });
      await fetchTab();
      _toast('أُرسلت الدعوة — بانتظار رد الموظف (48 ساعة صلاحية)');
    });
  }

  /// مراجعة أهلية حساب قبل دعوته (تقرير الخادم عن الموافقة الموثقة).
  Future<void> _grantReview() async {
    if (store == null) return;
    final input = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _GrantReviewForm(),
    );
    if (input == null || !mounted) return;
    await run(() async {
      final res = await api.staffGrantReview(
        branchWalletId: store!.branchWalletId,
        phone: input['phone'] as String,
        role: input['role'] as String,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('نتيجة مراجعة الإسناد', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(label: 'الحساب', value: '****${serverText(res, 'phoneHint')}', icon: Icons.phone_rounded),
              ServerInfoRow(label: 'الدور', value: _roleLabels[serverText(res, 'role')] ?? serverText(res, 'role'), icon: Icons.badge_outlined),
              ServerInfoRow(
                label: 'أهلية الموافقة',
                value: res['eligibleForConsentReview'] == true ? 'مؤهل لمسار الدعوة' : 'غير مؤهل',
                icon: Icons.verified_outlined,
              ),
              ServerInfoRow(
                label: 'متطلب',
                value: serverText(res, 'reason') == 'EMPLOYEE_CONSENT_WORKFLOW_REQUIRED' ? 'موافقة الموظف الموثقة إلزامية' : serverText(res, 'reason'),
                valueColor: A2Z.warnOf(context),
                icon: Icons.info_outline_rounded,
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('فهمت', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _cancelInvitation(Map<String, dynamic> inv) async {
    if (store == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إلغاء الدعوة', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('دعوة ${_roleLabels[serverText(inv, 'role')]} — تُلغى فوراً ويمكن إرسال دعوة جديدة بعدها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إلغاء الدعوة', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.staffInvitationCancel(
        branchWalletId: serverText(inv, 'branchWalletId'),
        invitationId: serverText(inv, 'invitationId'),
        expectedRevision: serverInt(inv['revision']),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
      _toast('أُلغيت الدعوة');
    });
  }

  // ================== رد الموظف على دعواته ==================
  Future<void> _respond(Map<String, dynamic> inv, bool accept) async {
    await run(() async {
      final key = MerchantApi.newKey();
      await api.staffInvitationRespond(
        branchWalletId: serverText(inv, 'branchWalletId'),
        invitationId: serverText(inv, 'invitationId'),
        expectedRevision: serverInt(inv['revision']),
        decision: accept ? 'ACCEPT' : 'DECLINE',
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
      _toast(accept ? 'قُبلت الدعوة — أصبحت ضمن فريق الفرع' : 'رُفضت الدعوة');
    });
  }

  // ================== سحب إسناد ==================
  Future<void> _revokeMember(Map<String, dynamic> m) async {
    if (store == null) return;
    final role = serverText(m, 'role');
    await run(() async {
      final review = await api.staffRevocationReview(
        branchWalletId: store!.branchWalletId,
        staffUserId: serverText(m, 'userId'),
        role: role,
      );
      if (!sessionValid) return;
      final primary = review['expectedPrimaryCashier'] == true;
      final roleEntryId = serverText(review, 'roleEntryId').isEmpty ? null : serverText(review, 'roleEntryId');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: Text('سحب دور ${_roleLabels[role] ?? role}', style: const TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('سيُسحب الدور من ${serverText(m, 'name')}.', style: const TextStyle(fontSize: 13)),
              if (primary) ...[
                const SizedBox(height: 6),
                const Text('سيسحب أيضاً إسناد مدير الصندوق الأساسي للفرع.', style: TextStyle(fontSize: 12.5, color: Colors.redAccent)),
              ],
              const SizedBox(height: 8),
              const Text('لا تتأثر الأدوار الأخرى للموظف — سجل الدعوة يُحفظ تاريخياً.', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.destructiveOf(ctx),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
              ),
              child: const Text('سحب الدور نهائياً', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      if (ok != true) return;
      final key = MerchantApi.newKey();
      await api.removeStaff(
        branchWalletId: store!.branchWalletId,
        staffUserId: serverText(m, 'userId'),
        role: role,
        roleEntryId: roleEntryId,
        expectedPrimaryCashier: primary,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opStatusKind = 'revocation';
      });
      await fetchTab();
      _toast('سُحب دور الموظف');
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'فريق العمل (خادمية)',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: tab == 'team' && store != null
          ? FloatingActionButton.extended(
              onPressed: busy ? null : _invite,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('دعوة موظف', style: TextStyle(fontWeight: FontWeight.w900)),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                if (opKey != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: opStatusKind == 'revocation'
                        ? (k) => api.staffRevocationStatus(store?.branchWalletId ?? '', k)
                        : api.staffInvitationStatus,
                    title: opStatusKind == 'revocation' ? 'سحب إسناد' : 'دعوة فريق',
                    receiptSummary: (r) => r['removed'] == true
                        ? 'سُحب الدور ${r['removedRole'] == true ? 'والإسناد' : ''}${r['removedPrimaryCashier'] == true ? ' ومدير الصندوق' : ''}'
                        : 'الدعوة: ${_invitationStatusLabel(serverText(r, 'status'))} — الدور ${_roleLabels[serverText(r, 'role')] ?? ''}',
                    onResolved: () {},
                  ),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                serverSelect(
                  context,
                  'التبويب',
                  tab,
                  const {'team': 'فريق فرعي', 'mine': 'دعواتي الواردة'},
                  busy ? null : (v) => run(() async {
                        if (v == null) return;
                        setState(() {
                          tab = v;
                          opKey = null;
                        });
                        await fetchTab();
                      }),
                  Icons.groups_rounded,
                ),
                const SizedBox(height: 14),
                ...(tab == 'team' ? _teamBody() : _mineBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _teamBody() {
    if (teamRes == null) {
      return [
        if (!busy)
          ServerEmpty(
            title: 'إدارة الفريق لمالك المركز حصراً',
            sub: 'حسابك في هذا الفرع ليس مالك المركز — انتقل إلى تبويب «دعواتي الواردة» إن دُعيت لفريق',
            icon: Icons.groups_rounded,
          ),
      ];
    }
    return [
      ServerSectionHeader(
        title: 'فريق ${serverTextRow()}',
        icon: Icons.groups_rounded,
        subtitle: 'الأدوار المسندة والدعوات الجارية — الإسناد يتطلب موافقة الموظف',
      ),
      const SizedBox(height: 4),
      ServerSecondaryButton(
        label: 'مراجعة أهلية حساب قبل دعوته',
        icon: Icons.fact_check_outlined,
        onPressed: busy ? null : _grantReview,
      ),
      const SizedBox(height: 8),
      if (members.isEmpty) const ServerEmpty(title: 'لا يوجد أعضاء — أعضاء الفريق هنا', icon: Icons.person_outline_rounded),
      ...members.map((m) {
        final role = serverText(m, 'role');
        final primary = m['isPrimaryCashier'] == true;
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: A2Z.softBgOf(context),
                  child: Text(
                    serverText(m, 'name').isEmpty ? '؟' : serverText(m, 'name').substring(0, 1),
                    style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.primaryOf(context)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(serverText(m, 'name'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)))),
                StatusChip(_roleLabels[role] ?? role, tone: primary ? 'warn' : 'info', small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'المعرّف', value: serverText(m, 'userId'), icon: Icons.badge_outlined),
              if (primary) ServerInfoRow(label: 'مدير الصندوق الأساسي', value: 'نعم', valueColor: A2Z.warnOf(context), icon: Icons.point_of_sale_rounded),
              const SizedBox(height: 8),
              ServerSecondaryButton(
                label: 'سحب الدور (بإقرار صريح)',
                icon: Icons.person_remove_alt_1_rounded,
                onPressed: busy ? null : () => _revokeMember(m),
              ),
            ],
          ),
        );
      }),
      const SizedBox(height: 12),
      const ServerSectionHeader(title: 'دعوات الفرع الجارية', icon: Icons.mail_outline_rounded),
      const SizedBox(height: 4),
      if (teamInvitations.isEmpty) const ServerEmpty(title: 'لا توجد دعوات', icon: Icons.mail_outline_rounded),
      ...teamInvitations.map((inv) {
        final status = serverText(inv, 'status');
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.phone_rounded, size: 16, color: A2Z.ink3Of(context)),
                const SizedBox(width: 6),
                Text('****${serverText(inv, 'phoneHint')}', style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context))),
                const SizedBox(width: 8),
                StatusChip(_roleLabels[serverText(inv, 'role')] ?? serverText(inv, 'role'), tone: 'info', small: true),
                const Spacer(),
                StatusChip(_invitationStatusLabel(status), tone: status == 'INVITED' ? 'warn' : (status == 'ACCEPTED' ? 'ok' : 'mute'), small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'أُرسلت', value: serverText(inv, 'invitedAt').split('T').first, icon: Icons.schedule_rounded),
              ServerInfoRow(label: 'تنتهي', value: serverText(inv, 'expiresAt').split('T').first, icon: Icons.event_busy_rounded),
              ServerInfoRow(label: 'المراجعة', value: 'نسخة ${serverInt(inv['revision'])}', icon: Icons.history_rounded),
              const SizedBox(height: 8),
              if (status == 'INVITED')
                ServerSecondaryButton(
                  label: 'إلغاء الدعوة',
                  icon: Icons.block_rounded,
                  onPressed: busy ? null : () => _cancelInvitation(inv),
                ),
            ],
          ),
        );
      }),
    ];
  }

  String serverTextRow() => teamRes == null ? '' : serverText(teamRes!, 'branchName');

  List<Widget> _mineBody() {
    return [
      const ServerSectionHeader(
        title: 'دعواتي الواردة',
        icon: Icons.mail_rounded,
        subtitle: 'اقبل أو ارفض دعوات الفروع — القبول يمنح الدور فوراً',
      ),
      const SizedBox(height: 4),
      if (myInvitations.isEmpty && !busy) const ServerEmpty(title: 'لا توجد دعوات واردة', icon: Icons.mail_outline_rounded),
      ...myInvitations.map((inv) {
        final status = serverText(inv, 'status');
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(serverText(inv, 'branchName'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                ),
                StatusChip(_roleLabels[serverText(inv, 'role')] ?? serverText(inv, 'role'), tone: 'info', small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'الحالة', value: _invitationStatusLabel(status), icon: Icons.info_outline_rounded),
              ServerInfoRow(label: 'أُرسلت', value: serverText(inv, 'invitedAt').split('T').first, icon: Icons.schedule_rounded),
              ServerInfoRow(label: 'تنتهي', value: serverText(inv, 'expiresAt').split('T').first, icon: Icons.event_busy_rounded),
              if (status == 'ACCEPTED' && serverText(inv, 'roleEntryId').isNotEmpty)
                ServerInfoRow(label: 'إسناد الدور', value: 'مفعّل', valueColor: A2Z.okOf(context), icon: Icons.check_circle_outline_rounded),
              const SizedBox(height: 8),
              if (status == 'INVITED')
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: busy ? null : () => _respond(inv, true),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('قبول', style: TextStyle(fontWeight: FontWeight.w900)),
                      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : () => _respond(inv, false),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w800)),
                      style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    ),
                  ),
                ]),
            ],
          ),
        );
      }),
    ];
  }
}

class _InviteForm extends StatefulWidget {
  const _InviteForm();

  @override
  State<_InviteForm> createState() => _InviteFormState();
}

class _InviteFormState extends State<_InviteForm> {
  final phone = TextEditingController();
  String role = 'CASHIER';

  @override
  void dispose() {
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('دعوة موظف للفرع', style: TextStyle(fontWeight: FontWeight.w900)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'هاتف الموظف (4-15 رقماً) *', prefixIcon: Icon(Icons.phone_rounded)),
          ),
          const SizedBox(height: 12),
          serverSelect(
            context,
            'الدور',
            role,
            const {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'},
            (v) => setState(() => role = v ?? 'CASHIER'),
            Icons.badge_outlined,
          ),
          const SizedBox(height: 10),
          const Text(
            'الدعوة صلاحيتها 48 ساعة — القبول من الموظف يمنح الدور فوراً. الإسناد المباشر (add-staff) موقوف نهائياً على الخادم.',
            style: TextStyle(fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final p = phone.text.trim();
            if (!RegExp(r'^\d{4,15}$').hasMatch(p)) return;
            Navigator.pop(context, {'phone': p, 'role': role, 'expectedRevision': 0, 'invitationId': null});
          },
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('إرسال الدعوة', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

class _GrantReviewForm extends StatefulWidget {
  const _GrantReviewForm();

  @override
  State<_GrantReviewForm> createState() => _GrantReviewFormState();
}

class _GrantReviewFormState extends State<_GrantReviewForm> {
  final phone = TextEditingController();
  String role = 'CASHIER';

  @override
  void dispose() {
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('مراجعة أهلية إسناد', style: TextStyle(fontWeight: FontWeight.w900)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'هاتف الحساب', prefixIcon: Icon(Icons.phone_rounded)),
          ),
          const SizedBox(height: 12),
          serverSelect(
            context,
            'الدور المزمع',
            role,
            const {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'},
            (v) => setState(() => role = v ?? 'CASHIER'),
            Icons.badge_outlined,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final p = phone.text.trim();
            if (!RegExp(r'^\d{4,15}$').hasMatch(p)) return;
            Navigator.pop(context, {'phone': p, 'role': role});
          },
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('مراجعة', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}
