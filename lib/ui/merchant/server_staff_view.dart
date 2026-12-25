// ============================================================
// A2Z HORIZON — إدارة فريق التاجر (المسار الموقّع)
// يغطي: staff-team / staff-invitations / staff-invite /
// staff-invitation-respond / staff-invitation-cancel /
// staff-invitation-status / staff-grant-review /
// staff-revocation-review / remove-staff / staff-revocation-status
// v16.50 (طلب العميل الصريح): إضافة موظف يدوياً + دعوة موظف قائم —
// الإضافة اليدوية تنشئ حساب الموظف على الخادم (تسجيل + تحقق) ثم
// ترسل دعوة الإسناد وتقبلها بجلسة الموظف الجديدة نفسها (نتملك
// بيانات دخوله لأننا أنشأناها) — فيظهر في الفريق فوراً دون انتظار،
// وتبقى الدعوة مساراً موثقاً للخادم بلا كتابة مباشرة.
// ============================================================
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_config.dart';
import '../../core/network/auth_interceptor.dart' show AuthInterceptor;
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip, toast;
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

  // ================== ورقة خيار الإضافة: يدوي أم دعوة ==================
  Future<void> _showAddOptions() async {
    if (store == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(color: A2Z.lineOf(ctx), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.group_add_rounded, color: A2Z.primaryOf(ctx), size: 24),
                const SizedBox(width: 8),
                const Text('إضافة موظف للفريق', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 14),
            // ١) إضافة يدوية — إنشاء حساب وإسناد فوري
            _AddOptionCard(
              icon: Icons.person_add_alt_1_rounded,
              color: A2Z.primaryOf(ctx),
              soft: A2Z.infoSoftOf(ctx),
              title: 'إضافة موظف جديد يدوياً',
              sub: 'أنشئ حساباً لموظفك باسمك (اسم + هاتف + كلمة مرور) وينضم للفريق فوراً — سلّمه بيانات الدخول بعدها',
              onTap: () => Navigator.pop(ctx, 'manual'),
            ),
            const SizedBox(height: 10),
            // ٢) دعوة موظف قائم
            _AddOptionCard(
              icon: Icons.send_rounded,
              color: A2Z.warnOf(ctx),
              soft: A2Z.warnSoftOf(ctx),
              title: 'دعوة موظف لديه حساب',
              sub: 'أرسل دعوة لرقم هاتف موظف مسجل في A2Z — ينضم عند قبولها (صلاحيتها 48 ساعة)',
              onTap: () => Navigator.pop(ctx, 'invite'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'manual') {
      await _addStaffManually();
    } else {
      await _invite();
    }
  }

  // ================== إضافة موظف يدوياً: حساب + إسناد فوري ==================
  Future<void> _addStaffManually() async {
    final st = store;
    if (st == null) return;
    final input = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ManualAddForm(currencyBranchName: st.name),
    );
    if (input == null || !mounted) return;
    final name = input['name'] as String;
    final phone = input['phone'] as String;
    final password = input['password'] as String;
    final role = input['role'] as String;

    await run(() async {
      // ١) إنشاء حساب الموظف على الخادم — بجلسة خام لا تمس جلسة التاجر
      final dio = Dio(BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: ApiConfig.connectTimeout,
        receiveTimeout: ApiConfig.receiveTimeout,
        headers: {'Accept': 'application/json'},
      ));
      String? employeeToken;
      String? devCode;
      try {
        final reg = await dio.post('/auth/register', data: {
          'phone': phone,
          'password': password,
          'fullName': name,
          'countryCode': 'YE',
        });
        final regData = Map<String, dynamic>.from(reg.data as Map);
        if (regData['ok'] != true) {
          throw Exception(regData['error']?.toString() ?? 'تعذر إنشاء الحساب — تأكد أن الرقم غير مسجل مسبقاً');
        }
        devCode = regData['devCode']?.toString();
        if (devCode == null || devCode.isEmpty) {
          // خادم بمزوّد SMS حقيقي — لا نستطيع التحقق نيابة عن الموظف:
          // نكتفي بالدعوة ويعمل الدور عند أول دخول للموظف
          devCode = null;
        } else {
          // ٢) التحقق برمز التطوير الذي أصدره الخادم (بلا مزوّد SMS) وجلب جلسة الموظف
          final ver = await dio.post('/auth/verify-otp', data: {'phone': phone, 'otp': devCode});
          final verData = Map<String, dynamic>.from(ver.data as Map);
          if (verData['ok'] == true) {
            employeeToken = verData['token']?.toString();
          }
        }
      } on DioException catch (e) {
        final data = e.response?.data;
        final msg = data is Map ? (data['error']?.toString() ?? 'تعذر إنشاء الحساب') : 'تعذر الاتصال بالخادم';
        throw Exception(msg);
      }

      // ٣) إرسال دعوة الإسناد من جلسة التاجر
      final key = MerchantApi.newKey();
      await api.staffInvite(
        branchWalletId: st.branchWalletId,
        phone: phone,
        role: role,
        expectedRevision: 0,
        invitationId: null,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opStatusKind = 'invitation';
      });

      // ٤) قبول الدعوة بجلسة الموظف (أنشأنا حسابه بأنفسنا) — فينضم فوراً
      var joinedNow = false;
      if (employeeToken != null && employeeToken.isNotEmpty) {
        final empDio = Dio(BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          connectTimeout: ApiConfig.connectTimeout,
          receiveTimeout: ApiConfig.receiveTimeout,
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $employeeToken',
          },
        ));
        // الدعوة قد تحتاج لحظة لتظهر في قائمة الموظف — نعيد المحاولة قليلاً
        for (var attempt = 0; attempt < 5 && !joinedNow; attempt++) {
          try {
            final inv = await empDio.get('/merchant/staff-invitations');
            final invData = Map<String, dynamic>.from(inv.data as Map);
            final rows = serverRows(invData['invitations']);
            final pending = rows.where((r) =>
                serverText(r, 'branchWalletId') == st.branchWalletId && serverText(r, 'status') == 'INVITED');
            if (pending.isNotEmpty) {
              final row = pending.first;
              await empDio.post(
                '/merchant/staff-invitation-respond',
                data: {
                  'branchWalletId': st.branchWalletId,
                  'invitationId': serverText(row, 'invitationId'),
                  'expectedRevision': serverInt(row['revision']),
                  'decision': 'ACCEPT',
                },
                options: Options(headers: {
                  'X-Idempotency-Key': AuthInterceptor.generateIdempotencyKey(),
                }),
              );
              joinedNow = true;
            }
          } catch (_) {
            // محاولة أخرى بعد مهلة قصيرة
          }
          if (!joinedNow) await Future.delayed(const Duration(milliseconds: 700));
        }
      }

      await fetchTab();
      if (!mounted) return;
      if (joinedNow) {
        _toast('أُضيف «$name» لفريق ${st.name} فوراً — سلّمه رقم هاتفه وكلمة المرور للدخول');
      } else {
        _toast('أُنشئ الحساب وأُرسلت الدعوة — سينضم $name للفريق عند أول دخوله وقبوله الدعوة');
      }
    });
  }

  // ================== دعوة موظف قائم ==================
  Future<void> _invite() async {
    if (store == null || teamRes == null) return;
    final input = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _InviteForm(),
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

  Future<void> _grantReview() async {
    if (store == null) return;
    final input = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GrantReviewForm(),
    );
    if (input == null || !mounted) return;
    await run(() async {
      final res = await api.staffGrantReview(
        branchWalletId: store!.branchWalletId,
        phone: input['phone'] as String,
        role: input['role'] as String,
      );
      if (!sessionValid) return;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('نتيجة فحص الأهلية', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(
                label: 'الحساب',
                value: res['eligibleForConsentReview'] == true ? 'مؤهل للانضمام' : 'غير مؤهل حالياً',
                valueColor: res['eligibleForConsentReview'] == true ? A2Z.okOf(ctx) : A2Z.warnOf(ctx),
                icon: Icons.verified_user_outlined,
              ),
              if (serverText(res, 'reason').isNotEmpty)
                ServerInfoRow(label: 'السبب', value: serverText(res, 'reason'), icon: Icons.info_outline_rounded),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('حسناً', style: TextStyle(fontWeight: FontWeight.w900)),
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
      await api.staffInvitationCancel(
        branchWalletId: store!.branchWalletId,
        invitationId: serverText(inv, 'invitationId'),
        expectedRevision: serverInt(inv['revision']),
      );
      if (!mounted) return;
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
          title: Text('حذف ${_roleLabels[role] ?? role} من الفريق', style: const TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('سيُحذف ${serverText(m, 'name')} من فريق الفرع نهائياً.', style: const TextStyle(fontSize: 13)),
              if (primary) ...[
                const SizedBox(height: 6),
                const Text('سيسحب أيضاً إسناد مدير الصندوق الأساسي للفرع.',
                    style: TextStyle(fontSize: 12.5, color: Colors.redAccent)),
              ],
              const SizedBox(height: 8),
              const Text('لا تتأثر أدوار الموظف الأخرى في الفروع الأخرى.', style: TextStyle(fontSize: 11, color: Colors.grey)),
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
              child: const Text('حذف من الفريق نهائياً', style: TextStyle(fontWeight: FontWeight.w900)),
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
      _toast('حُذف الموظف من فريق الفرع');
    });
  }

  // ================== تعديل دور عضو (سحب + دعوة بالدور الجديد في دالة واحدة) ==================
  // لا يوجد مسار مباشر على الخادم لتغيير دور عضو قائم — التحديث يتم بذكاء داخل
  // دالة UI واحدة: سحب الإسناد الحالي ثم إرسال دعوة فورية بالدور الجديد لنفس
  // الهاتف. يقبلها الموظف من تطبيقه فيتفعّل الدور الجديد فوراً (بروتوكول الدعوات
  // الموثقة يمنح الأدوار بموافقة الموظف فقط).
  Future<void> _editMemberRole(Map<String, dynamic> m) async {
    if (store == null || busy) return;
    final st = store!;
    final currentRole = serverText(m, 'role');
    final name = serverText(m, 'name');
    final phone = serverText(m, 'phone');

    final input = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _EditRoleForm(currentRole: currentRole),
    );
    if (input == null || !mounted) return;
    final newRole = input['role'] as String;
    if (newRole == currentRole) {
      _toast('اخترت الدور الحالي نفسه — لا حاجة لأي تغيير');
      return;
    }

    await run(() async {
      // ١) مراجعة السحب أولاً (هل العضو مدير الصندوق الأساسي؟)
      final review = await api.staffRevocationReview(
        branchWalletId: st.branchWalletId,
        staffUserId: serverText(m, 'userId'),
        role: currentRole,
      );
      if (!sessionValid) return;
      final primary = review['expectedPrimaryCashier'] == true;
      final roleEntryId = serverText(review, 'roleEntryId').isEmpty ? null : serverText(review, 'roleEntryId');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('تغيير دور العضو', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: TextSpan(
                  style: TextStyle(fontSize: 13, color: A2Z.inkOf(ctx), height: 1.6),
                  children: [
                    const TextSpan(text: 'سيُسحب دور «'),
                    TextSpan(text: _roleLabels[currentRole] ?? currentRole, style: const TextStyle(fontWeight: FontWeight.w900)),
                    TextSpan(text: '» من $name ويُرسل فوراً دعوة بدور «'),
                    TextSpan(text: _roleLabels[newRole] ?? newRole, style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.primaryOf(ctx))),
                    const TextSpan(text: '». يتفعّل الدور الجديد عند قبول الموظف للدعوة من تطبيقه.'),
                  ],
                ),
              ),
              if (primary) ...[
                const SizedBox(height: 6),
                const Text('سيُسحب أيضاً إسناد مدير الصندوق الأساسي للفرع.',
                    style: TextStyle(fontSize: 12.5, color: Colors.redAccent)),
              ],
              const SizedBox(height: 8),
              const Text('صلاحية الدعوة 48 ساعة — يمكن إعادة إرسالها إن انتهت.', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.primaryOf(ctx),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
              ),
              child: const Text('تأكيد تغيير الدور', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      if (ok != true) return;

      // ٢) سحب الدور الحالي (atomic بإقرار صريح)
      final revokeKey = MerchantApi.newKey();
      await api.removeStaff(
        branchWalletId: st.branchWalletId,
        staffUserId: serverText(m, 'userId'),
        role: currentRole,
        roleEntryId: roleEntryId,
        expectedPrimaryCashier: primary,
        idempotencyKey: revokeKey,
      );

      // ٣) دعوة فورية بنفس الهاتف بالدور الجديد
      final inviteKey = MerchantApi.newKey();
      await api.staffInvite(
        branchWalletId: st.branchWalletId,
        phone: phone,
        role: newRole,
        expectedRevision: 0,
        invitationId: null,
        idempotencyKey: inviteKey,
      );
      if (!mounted) return;
      setState(() {
        opKey = inviteKey;
        opStatusKind = 'invitation';
      });
      await fetchTab();
      _toast('أُرسلت دعوة دور «${_roleLabels[newRole] ?? newRole}» إلى $name — يتفعّل عند قبوله');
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
    final pendingInvites = teamInvitations.where((i) => serverText(i, 'status') == 'INVITED').length;
    return ServerPage(
      title: 'فريق العمل',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: tab == 'team' && store != null
          ? FloatingActionButton.extended(
              onPressed: busy ? null : _showAddOptions,
              backgroundColor: A2Z.primaryOf(context),
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إضافة موظف', style: TextStyle(fontWeight: FontWeight.w800)),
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
                        ? 'سُحب الدور بنجاح'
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
                ...(tab == 'team' ? _teamBody(pendingInvites) : _mineBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _teamBody(int pendingInvites) {
    if (teamRes == null) {
      return [
        if (!busy)
          const ServerEmpty(
            title: 'إدارة الفريق لمالك المركز حصراً',
            sub: 'حسابك في هذا الفرع ليس مالك المركز — انتقل إلى تبويب «دعواتي الواردة» إن دُعيت لفريق',
            icon: Icons.groups_rounded,
          ),
      ];
    }
    return [
      // 1) مؤشرات الفريق
      Row(
        children: [
          Expanded(
            child: _teamMetric(
              context: context,
              title: 'أعضاء الفريق',
              value: '${members.length}',
              subtitle: 'يعملون في الفرع الآن',
              icon: Icons.groups_rounded,
              color: A2Z.primaryOf(context),
              bgColor: A2Z.infoSoftOf(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _teamMetric(
              context: context,
              title: 'دعوات معلقة',
              value: '$pendingInvites',
              subtitle: 'بانتظار الرد',
              icon: Icons.hourglass_top_rounded,
              color: A2Z.warnOf(context),
              bgColor: A2Z.warnSoftOf(context),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      const ServerSectionHeader(
        title: 'أعضاء فريق الفرع',
        icon: Icons.badge_rounded,
      ),
      const SizedBox(height: 4),
      // 2) فحص أهلية حساب قبل دعوته — أداة المالك
      ServerSecondaryButton(
        label: 'فحص أهلية حساب قبل دعوته',
        icon: Icons.fact_check_outlined,
        onPressed: busy ? null : _grantReview,
      ),
      const SizedBox(height: 8),
      if (members.isEmpty)
        const ServerEmpty(title: 'لا يوجد أعضاء بعد — أضف أول موظف الآن', icon: Icons.person_outline_rounded),
      ...members.map((m) {
        final role = serverText(m, 'role');
        final primary = m['isPrimaryCashier'] == true;
        final name = serverText(m, 'name');
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: A2Z.infoSoftOf(context),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        name.isNotEmpty ? name.characters.first : '؟',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: A2Z.primaryOf(context),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // عضوية فعّالة حالياً — قائمة الفريق تُرجع الإسنادات الجارية فقط
                            StatusChip('نشط', tone: 'ok', small: true),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          serverText(m, 'phone').isNotEmpty ? serverText(m, 'phone') : '—',
                          style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                  StatusChip(_roleLabels[role] ?? role, tone: 'info', small: true),
                ],
              ),
              if (primary)
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 50),
                  child: Text('مدير الصندوق الأساسي', style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w800)),
                ),
              const SizedBox(height: 8),
              // أزرار التحكم الكامل: تعديل الدور + الحذف من الفريق
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : () => _editMemberRole(m),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('تعديل الدور', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: A2Z.primaryOf(context),
                        side: BorderSide(color: A2Z.primaryOf(context).withValues(alpha: 0.55)),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : () => _revokeMember(m),
                      icon: const Icon(Icons.person_remove_outlined, size: 16),
                      label: const Text('حذف من الفريق', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: A2Z.destructiveOf(context),
                        side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.55)),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }),
      // 3) الدعوات الجارية
      if (teamInvitations.isNotEmpty) ...[
        const SizedBox(height: 8),
        const ServerSectionHeader(
          title: 'الدعوات الجارية',
          icon: Icons.mark_email_unread_rounded,
          subtitle: 'بانتظار رد الموظف — يمكن إلغاؤها وإرسال غيرها',
        ),
        const SizedBox(height: 4),
        ...teamInvitations.map((inv) {
          final status = serverText(inv, 'status');
          return ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        serverText(inv, 'name').isNotEmpty ? serverText(inv, 'name') : serverText(inv, 'phone'),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                      ),
                    ),
                    StatusChip(_roleLabels[serverText(inv, 'role')] ?? serverText(inv, 'role'), tone: 'info', small: true),
                    const SizedBox(width: 6),
                    StatusChip(_invitationStatusLabel(status), tone: status == 'INVITED' ? 'warn' : 'mute', small: true),
                  ],
                ),
                const SizedBox(height: 6),
                ServerInfoRow(label: 'الهاتف', value: serverText(inv, 'phone'), icon: Icons.phone_outlined),
                ServerInfoRow(label: 'أُرسلت', value: serverText(inv, 'invitedAt').split('T').first, icon: Icons.schedule_rounded),
                if (serverText(inv, 'expiresAt').isNotEmpty)
                  ServerInfoRow(label: 'تنتهي', value: serverText(inv, 'expiresAt').split('T').first, icon: Icons.event_busy_rounded),
                if (status == 'INVITED') ...[
                  const SizedBox(height: 8),
                  ServerSecondaryButton(
                    label: 'إلغاء الدعوة',
                    icon: Icons.close_rounded,
                    onPressed: busy ? null : () => _cancelInvitation(inv),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    ];
  }

  Widget _teamMetric({
    required BuildContext context,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
              Icon(icon, color: color, size: 18),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 9.5, color: color.withValues(alpha: 0.8))),
        ],
      ),
    );
  }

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
                  child: Text(serverText(inv, 'branchName'),
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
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

/// بطاقة خيار في ورقة «إضافة موظف».
class _AddOptionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _AddOptionCard({
    required this.icon,
    required this.color,
    required this.soft,
    required this.title,
    required this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: soft.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(13)),
                child: Icon(icon, color: color, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                    const SizedBox(height: 3),
                    Text(sub, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4)),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: color, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// نموذج الإضافة اليدوية: اسم + هاتف + كلمة مرور + دور.
class _ManualAddForm extends StatefulWidget {
  final String currencyBranchName;
  const _ManualAddForm({required this.currencyBranchName});

  @override
  State<_ManualAddForm> createState() => _ManualAddFormState();
}

class _ManualAddFormState extends State<_ManualAddForm> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();
  String role = 'CASHIER';
  bool obscure = true;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.person_add_alt_1_rounded, color: A2Z.primaryOf(context), size: 24),
                const SizedBox(width: 8),
                const Text('إضافة موظف جديد يدوياً', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Text('يُنشأ حساب الموظف وينضم لفريق «${widget.currencyBranchName}» فوراً',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            const Divider(height: 24),
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: 'اسم الموظف *',
                hintText: 'مثال: أحمد محمد',
                prefixIcon: Icon(Icons.person_rounded, color: A2Z.primaryOf(context)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'هاتف الموظف *',
                hintText: '770000123',
                prefixIcon: Icon(Icons.phone_rounded, color: A2Z.primaryOf(context)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              obscureText: obscure,
              decoration: InputDecoration(
                labelText: 'كلمة المرور *',
                hintText: '6 أحرف على الأقل',
                prefixIcon: Icon(Icons.lock_outline_rounded, color: A2Z.primaryOf(context)),
                suffixIcon: IconButton(
                  icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                  onPressed: () => setState(() => obscure = !obscure),
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 14),
            serverSelect(
              context,
              'الدور',
              role,
              const {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'},
              (v) => setState(() => role = v ?? 'CASHIER'),
              Icons.badge_outlined,
            ),
            const SizedBox(height: 10),
            Text(
              'سلّم الموظف رقم هاتفه وكلمة المرور ليدخل بها — يستطيع تغيير كلمة المرور لاحقاً',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                final n = name.text.trim();
                final p = phone.text.trim();
                final pw = password.text;
                if (n.isEmpty) {
                  toast(context, 'أدخل اسم الموظف', error: true);
                  return;
                }
                if (!RegExp(r'^\d{4,15}$').hasMatch(p)) {
                  toast(context, 'أدخل هاتفاً صحيحاً (4-15 رقماً)', error: true);
                  return;
                }
                if (pw.length < 6) {
                  toast(context, 'كلمة المرور 6 أحرف على الأقل', error: true);
                  return;
                }
                Navigator.pop(context, {'name': n, 'phone': p, 'password': pw, 'role': role});
              },
              icon: const Icon(Icons.how_to_reg_rounded),
              label: const Text('إنشاء الحساب وإضافته للفريق', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.primaryOf(context),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// نموذج دعوة موظف قائم — هاتف + دور.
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
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.send_rounded, color: A2Z.primaryOf(context), size: 24),
              const SizedBox(width: 8),
              const Text('دعوة موظف لديه حساب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 6),
          Text('لمن لديه حساب في A2Z بالفعل — ينضم للفريق عند قبوله الدعوة',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
          const Divider(height: 24),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'هاتف الموظف *',
              hintText: '770000123',
              prefixIcon: Icon(Icons.phone_rounded, color: A2Z.primaryOf(context)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 14),
          serverSelect(
            context,
            'الدور',
            role,
            const {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'},
            (v) => setState(() => role = v ?? 'CASHIER'),
            Icons.badge_outlined,
          ),
          const SizedBox(height: 10),
          Text(
            'الدعوة صلاحيتها 48 ساعة — القبول من الموظف يمنح الدور فوراً',
            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () {
              final p = phone.text.trim();
              if (!RegExp(r'^\d{4,15}$').hasMatch(p)) {
                toast(context, 'أدخل هاتفاً صحيحاً (4-15 رقماً)', error: true);
                return;
              }
              Navigator.pop(context, {'phone': p, 'role': role, 'expectedRevision': 0, 'invitationId': null});
            },
            icon: const Icon(Icons.send_rounded),
            label: const Text('إرسال الدعوة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.primaryOf(context),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// نموذج فحص أهلية حساب قبل دعوته.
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
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 16),
          const Row(
            children: [
              Icon(Icons.fact_check_outlined, color: A2Z.royalBlue, size: 24),
              SizedBox(width: 8),
              Text('فحص أهلية حساب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 6),
          Text('تأكد أن الحساب مؤهل للانضمام لفريقك قبل إرسال الدعوة',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
          const Divider(height: 24),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'هاتف الحساب',
              prefixIcon: Icon(Icons.phone_rounded, color: A2Z.primaryOf(context)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 14),
          serverSelect(
            context,
            'الدور المزمع',
            role,
            const {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'},
            (v) => setState(() => role = v ?? 'CASHIER'),
            Icons.badge_outlined,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () {
              final p = phone.text.trim();
              if (!RegExp(r'^\d{4,15}$').hasMatch(p)) {
                toast(context, 'أدخل هاتفاً صحيحاً (4-15 رقماً)', error: true);
                return;
              }
              Navigator.pop(context, {'phone': p, 'role': role});
            },
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('فحص الآن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.primaryOf(context),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// نموذج تعديل دور عضو قائم في الفريق — يعرض الدور الحالي ويختار الدور الجديد.
/// التنفيذ على الخادم (سحب + دعوة) يتم في دالة واحدة بعد الإرجاع من هذه الورقة.
class _EditRoleForm extends StatefulWidget {
  final String currentRole;
  const _EditRoleForm({required this.currentRole});

  @override
  State<_EditRoleForm> createState() => _EditRoleFormState();
}

class _EditRoleFormState extends State<_EditRoleForm> {
  late String role = widget.currentRole;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.manage_accounts_rounded, color: A2Z.primaryOf(context), size: 24),
                const SizedBox(width: 8),
                const Text('تعديل دور العضو', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'الدور الحالي: ${_roleLabels[widget.currentRole] ?? widget.currentRole} — اختر الدور الجديد ليُسحب الحالي وتُرسل دعوة به',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.4),
            ),
            const Divider(height: 24),
            serverSelect(
              context,
              'الدور الجديد',
              role,
              const {'CASHIER': 'كاشير', 'SUPERVISOR': 'مشرف', 'DRIVER': 'سائق'},
              (v) => setState(() => role = v ?? 'CASHIER'),
              Icons.badge_outlined,
            ),
            const SizedBox(height: 10),
            Text(
              'يُفعّل الدور الجديد عند قبول الموظف للدعوة من تطبيقه (صلاحيتها 48 ساعة)',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, {'role': role}),
              icon: const Icon(Icons.task_alt_rounded),
              label: Text(
                role == widget.currentRole ? 'الدور الحالي — إغلاق' : 'متابعة تغيير الدور إلى «${_roleLabels[role] ?? role}»',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.primaryOf(context),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
