// ============================================================
// A2Z HORIZON — فريق المزود والدعوات
// تبويب الفريق: الأعضاء (team) + دعوة (team-invite) + تغيير دور
//   (team-change-role) + إلغاء عضوية (team-revoke) + إعادة دعوة.
// تبويب دعواتي: الدعوات الواردة (team-invitations) + الرد
//   (team-respond: قبول/رفض).
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

class ProviderTeamView extends StatefulWidget {
  const ProviderTeamView({super.key, required this.registrationId});

  final String registrationId;

  @override
  State<ProviderTeamView> createState() => _ProviderTeamViewState();
}

class _ProviderTeamViewState extends State<ProviderTeamView>
    with RegistryOpsMixin<ProviderTeamView>, SingleTickerProviderStateMixin {
  bool loading = true;
  String? error;
  Map<String, dynamic>? teamRes;
  bool invitationsLoading = false;
  String? invitationsError;
  Map<String, dynamic>? invitationsRes;
  late final TabController tabController = TabController(length: 2, vsync: this);

  @override
  void initState() {
    super.initState();
    tabController.addListener(() {
      if (mounted && tabController.index == 1 && invitationsRes == null) {
        loadInvitations();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    tabController.dispose();
    disposeOperations();
    super.dispose();
  }

  List<Map<String, dynamic>> get memberships =>
      serverRows(teamRes?['memberships']);

  List<String> get allowedRoles =>
      serverRows(teamRes?['allowedRoles']).map((r) => r.toString()).toList();

  List<Map<String, dynamic>> get invitations =>
      serverRows(invitationsRes?['memberships']);

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await RegistryApi.team(widget.registrationId);
      if (!mounted) return;
      setState(() {
        teamRes = res;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> loadInvitations() async {
    setState(() {
      invitationsLoading = true;
      invitationsError = null;
    });
    try {
      final res = await RegistryApi.teamInvitations();
      if (!mounted) return;
      setState(() {
        invitationsRes = res;
        invitationsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        invitationsError = e.toString();
        invitationsLoading = false;
      });
    }
  }

  void _applyMembership(Map<String, dynamic> membership) {
    final list = [...memberships];
    final index = list.indexWhere((m) => m['id'] == membership['id']);
    if (index >= 0) {
      list[index] = membership;
    } else {
      list.insert(0, membership);
    }
    teamRes = {...teamRes ?? const <String, dynamic>{}, 'memberships': list};
  }

  Future<void> inviteMember({Map<String, dynamic>? existing}) async {
    final roles = allowedRoles;
    if (roles.isEmpty) return;
    final phone = TextEditingController();
    final isReinvite = existing != null;
    var role = isReinvite ? serverText(existing, 'role') : roles.first;
    if (!roles.contains(role)) role = roles.first;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, sheetSet) => SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ServerSectionHeader(
                      title: isReinvite ? 'إعادة دعوة العضو' : 'دعوة عضو جديد للفريق',
                      icon: Icons.person_add_alt_outlined,
                      subtitle: 'يجب أن يكون للحساب هاتف موثّق ونوع «عميل» — لا صلاحيات تشغيل أو دفع للعضوية.',
                    ),
                    const SizedBox(height: 12),
                    registryField(sheetCtx, phone,
                        label: 'رقم هاتف الحساب *',
                        icon: Icons.phone_rounded,
                        hint: '7xxxxxxxx',
                        keyboard: TextInputType.phone,
                        digits: true,
                        ltr: true),
                    const SizedBox(height: 10),
                    registrySelect(sheetCtx, 'الدور', role,
                        {for (final r in roles) r: registryRoleLabel(r)},
                        (v) => sheetSet(() => role = v!), Icons.manage_accounts_outlined),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(A2ZRadius.md)),
                      ),
                      onPressed: () => Navigator.pop(sheetCtx, true),
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: Text(isReinvite ? 'إعادة إرسال الدعوة' : 'إرسال الدعوة',
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final phoneValue = phone.text.trim();
    phone.dispose();
    if (ok != true) return;
    if (!RegExp(r'^\d{4,15}$').hasMatch(phoneValue)) {
      showError('رقم الهاتف يجب أن يكون 4-15 رقماً');
      return;
    }
    final res = await runPost(
      isReinvite ? 'إعادة دعوة عضو' : 'دعوة عضو للفريق',
      (key) => RegistryApi.teamInvite(
        key: key,
        registrationId: widget.registrationId,
        reviewedAt: serverText(teamRes ?? const {}, 'reviewedAt'),
        staffPhone: phoneValue,
        role: role,
        expectedRevision: isReinvite
            ? (num.tryParse(serverText(existing, 'revision')) ?? 0).toInt()
            : 0,
        membershipId: isReinvite ? serverText(existing, 'id') : null,
      ),
      statusPath: registryAction('team-operation-status'),
    );
    if (res != null) {
      final membership = serverMap(res['membership']);
      if (membership != null) {
        setState(() => _applyMembership(membership));
      }
    }
  }

  Future<void> changeRole(Map<String, dynamic> membership) async {
    final roles = allowedRoles;
    if (roles.isEmpty) return;
    var role = serverText(membership, 'role');
    if (!roles.contains(role)) role = roles.first;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, sheetSet) => SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ServerSectionHeader(title: 'تغيير دور العضو', icon: Icons.manage_accounts_outlined),
                  const SizedBox(height: 12),
                  registrySelect(sheetCtx, 'الدور الجديد', role,
                      {for (final r in roles) r: registryRoleLabel(r)},
                      (v) => sheetSet(() => role = v!), Icons.manage_accounts_outlined),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(A2ZRadius.md)),
                    ),
                    onPressed: () => Navigator.pop(sheetCtx, true),
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: const Text('تغيير الدور', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await runPost(
      'تغيير دور عضو',
      (key) => RegistryApi.teamChangeRole(
        key: key,
        membershipId: serverText(membership, 'id'),
        registrationId: widget.registrationId,
        reviewedAt: serverText(teamRes ?? const {}, 'reviewedAt'),
        expectedRevision: (num.tryParse(serverText(membership, 'revision')) ?? 0).toInt(),
        role: role,
      ),
      statusPath: registryAction('team-operation-status'),
    );
    if (res != null) {
      final updated = serverMap(res['membership']);
      if (updated != null) {
        setState(() => _applyMembership(updated));
      }
    }
  }

  Future<void> revokeMember(Map<String, dynamic> membership) async {
    final ok = await registryConfirm(
      context,
      title: 'إلغاء العضوية',
      message: 'سيتم إلغاء عضوية العضو (هاتف ****${serverText(membership, 'phoneHint')}) من فريق المنشأة. تُبقى إعادة الدعوة ممكنة لاحقاً.',
      confirmLabel: 'إلغاء العضوية',
    );
    if (!ok) return;
    final res = await runPost(
      'إلغاء عضوية',
      (key) => RegistryApi.teamRevoke(
        key: key,
        membershipId: serverText(membership, 'id'),
        registrationId: widget.registrationId,
        reviewedAt: serverText(teamRes ?? const {}, 'reviewedAt'),
        expectedRevision: (num.tryParse(serverText(membership, 'revision')) ?? 0).toInt(),
      ),
      statusPath: registryAction('team-operation-status'),
    );
    if (res != null) {
      final updated = serverMap(res['membership']);
      if (updated != null) {
        setState(() => _applyMembership(updated));
      }
    }
  }

  Future<void> respondInvitation(Map<String, dynamic> membership, String decision) async {
    final ok = await registryConfirm(
      context,
      title: decision == 'ACCEPT' ? 'قبول الدعوة' : 'رفض الدعوة',
      message: decision == 'ACCEPT'
          ? 'ستصبح عضواً في فريق «${serverText(membership, 'companyName')}» بدور «${registryRoleLabel(serverText(membership, 'role'))}». العضوية لا تمنح صلاحية تشغيل أو دفع.'
          : 'سيتم رفض دعوة فريق «${serverText(membership, 'companyName')}».',
      confirmLabel: decision == 'ACCEPT' ? 'قبول' : 'رفض',
    );
    if (!ok) return;
    final res = await runPost(
      decision == 'ACCEPT' ? 'قبول دعوة فريق' : 'رفض دعوة فريق',
      (key) => RegistryApi.teamRespond(
        key: key,
        membershipId: serverText(membership, 'id'),
        registrationId: serverText(membership, 'registrationId'),
        reviewedAt: serverText(membership, 'reviewedAt'),
        expectedRevision: (num.tryParse(serverText(membership, 'revision')) ?? 0).toInt(),
        decision: decision,
      ),
      statusPath: registryAction('team-operation-status'),
    );
    if (res != null) {
      final updated = serverMap(res['membership']);
      if (updated != null) {
        final list = [...invitations];
        final index = list.indexWhere((m) => m['id'] == updated['id']);
        if (index >= 0) list[index] = updated;
        invitationsRes = {...invitationsRes ?? const <String, dynamic>{}, 'memberships': list};
      }
      await loadInvitations();
    }
  }

  Widget _membershipCard(Map<String, dynamic> m) {
    final capabilities = serverMap(m['capabilities']) ?? const <String, dynamic>{};
    final status = serverText(m, 'status');
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.person_outline_rounded, size: 19, color: A2Z.primaryOf(context)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('عضو · هاتف ****${serverText(m, 'phoneHint')}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              Text(registryRoleLabel(serverText(m, 'role')),
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            ]),
          ),
          RegistryChip.off(context, registryMembershipStatusLabel(status)),
        ]),
        ServerInfoRow(label: 'الدور', value: registryRoleLabel(serverText(m, 'role')), icon: Icons.manage_accounts_outlined),
        ServerInfoRow(label: 'مراجعة العضوية', value: serverText(m, 'revision'), icon: Icons.tag_rounded),
        ServerInfoRow(label: 'معرّف العضوية', value: serverText(m, 'id'), icon: Icons.badge_outlined),
        ServerInfoRow(label: 'معرّف الحساب', value: serverText(m, 'staffUserId'), icon: Icons.link_rounded),
        ServerInfoRow(
            label: 'مطابقة اعتماد التسجيل',
            value: m['approvalCurrent'] == true ? 'نعم' : 'لا — مراجعة أحدث',
            icon: Icons.sync_rounded),
        ServerInfoRow(label: 'آخر تحديث', value: registryDate(serverText(m, 'updatedAt')), icon: Icons.update),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (capabilities['changeRole'] == true)
            ServerSecondaryButton(
              label: 'تغيير الدور',
              icon: Icons.manage_accounts_outlined,
              onPressed: opRunning ? null : () => changeRole(m),
            ),
          if (capabilities['reinvite'] == true)
            ServerSecondaryButton(
              label: 'إعادة الدعوة',
              icon: Icons.replay_rounded,
              onPressed: opRunning ? null : () => inviteMember(existing: m),
            ),
          if (capabilities['revoke'] == true)
            ServerSecondaryButton(
              label: 'إلغاء العضوية',
              icon: Icons.block_outlined,
              onPressed: opRunning ? null : () => revokeMember(m),
            ),
        ]),
      ]),
    );
  }

  Widget _invitationCard(Map<String, dynamic> m) {
    final capabilities = serverMap(m['capabilities']) ?? const <String, dynamic>{};
    final status = serverText(m, 'status');
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(serverText(m, 'kind') == 'WIFI_NETWORK'
              ? Icons.wifi_rounded
              : Icons.local_shipping_rounded,
              size: 20, color: A2Z.primaryOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(serverText(m, 'companyName'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
          ),
          RegistryChip.off(context, registryMembershipStatusLabel(status)),
        ]),
        ServerInfoRow(label: 'النوع', value: registryKindLabel(serverText(m, 'kind')), icon: Icons.category_outlined),
        ServerInfoRow(label: 'الدور المعروض', value: registryRoleLabel(serverText(m, 'role')), icon: Icons.manage_accounts_outlined),
        ServerInfoRow(label: 'مراجعة العضوية', value: serverText(m, 'revision'), icon: Icons.tag_rounded),
        ServerInfoRow(
            label: 'مطابقة اعتماد التسجيل',
            value: m['approvalCurrent'] == true ? 'نعم' : 'لا — مراجعة أحدث',
            icon: Icons.sync_rounded),
        ServerInfoRow(label: 'آخر تحديث', value: registryDate(serverText(m, 'updatedAt')), icon: Icons.update),
        if (capabilities['respond'] == true)
          Row(children: [
            Expanded(
              child: ServerPrimaryButton(
                label: 'قبول الدعوة',
                icon: Icons.check_rounded,
                onPressed: opRunning ? null : () => respondInvitation(m, 'ACCEPT'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ServerSecondaryButton(
                label: 'رفض الدعوة',
                icon: Icons.close_rounded,
                onPressed: opRunning ? null : () => respondInvitation(m, 'DECLINE'),
              ),
            ),
          ]),
        if (capabilities['readMemberWorkspace'] == true)
          const ServerNotice(
            message: 'عضويتك مقبولة — يحق لك عرض مساحة العمل عبر الدور المخصص (كتالوج/مخزون).',
            error: false,
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'فريق المزود',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: opRunning ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: loading || error != null || allowedRoles.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: opRunning ? null : () => inviteMember(),
              icon: const Icon(Icons.person_add_alt_outlined),
              label: const Text('دعوة عضو', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
      body: RegistrySessionGate(
        screenTitle: 'فريق المزود',
        child: loading
            ? registryLoading('جارٍ تحميل الفريق…')
            : error != null
                ? registryFatalView(context, error!, load)
                : SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(children: [
                          if (opRunning) const LinearProgressIndicator(),
                          if (buildOperationBanner() != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: buildOperationBanner(),
                            ),
                          Expanded(
                            child: Column(children: [
                              TabBar(
                                controller: tabController,
                                tabs: const [
                                  Tab(text: 'أعضاء الفريق', icon: Icon(Icons.groups_2_outlined, size: 18)),
                                  Tab(text: 'دعواتي', icon: Icon(Icons.mail_outline_rounded, size: 18)),
                                ],
                              ),
                              Expanded(
                                child: TabBarView(
                                  controller: tabController,
                                  children: [_teamTab(), _invitationsTab()],
                                ),
                              ),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _teamTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        ServerSectionHeader(
          title: 'أعضاء فريق المنشأة',
          icon: Icons.groups_2_outlined,
          subtitle: '«${registryKindLabel(serverText(teamRes ?? const {}, 'kind'))}» — العضوية صلاحية عمل فقط: لا تشغيل ولا دفع.',
        ),
        const SizedBox(height: 8),
        ServerCard(child: Column(children: [
          ServerInfoRow(label: 'معرّف التسجيل', value: serverText(teamRes ?? const {}, 'registrationId'), icon: Icons.link_rounded),
          ServerInfoRow(label: 'وقت اعتماد المراجعة', value: registryDate(serverText(teamRes ?? const {}, 'reviewedAt')), icon: Icons.event_available_outlined),
          ServerInfoRow(
              label: 'الأدوار المسموحة',
              value: allowedRoles.map(registryRoleLabel).join(' · '),
              icon: Icons.manage_accounts_outlined),
        ])),
        const SizedBox(height: 8),
        if (memberships.isEmpty)
          const ServerEmpty(
            title: 'لا يوجد أعضاء بعد',
            sub: 'ادعُ أول عضو برقم هاتفه وحدد دوره من الأزرار أدناه.',
            icon: Icons.groups_2_outlined,
          ),
        for (final m in memberships) _membershipCard(m),
      ],
    );
  }

  Widget _invitationsTab() {
    if (invitationsLoading) return registryLoading('جارٍ تحميل دعواتك…');
    if (invitationsError != null) {
      return registryFatalView(context, invitationsError!, loadInvitations);
    }
    if (invitationsRes == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ServerEmpty(
                title: 'دعواتك الواردة',
                sub: 'اضغط زر التحديث لعرض دعوات الفريق المرسلة إلى حسابك.',
                icon: Icons.mail_outline_rounded,
              ),
              ServerSecondaryButton(label: 'تحميل الدعوات', icon: Icons.refresh_rounded, onPressed: loadInvitations),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: loadInvitations,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const ServerSectionHeader(
            title: 'دعوات الفريق الواردة',
            icon: Icons.mail_outline_rounded,
            subtitle: 'كل دعوات عضوية وصلت لحسابك من مساحات العمل المعتمدة — بالرد من هنا فقط.',
          ),
          const SizedBox(height: 8),
          if (invitations.isEmpty)
            const ServerEmpty(
              title: 'لا توجد دعوات',
              sub: 'لم تُرسل أي دعوة فريق إلى هذا الحساب بعد.',
              icon: Icons.mail_outline_rounded,
            ),
          for (final m in invitations) _invitationCard(m),
        ],
      ),
    );
  }
}
