// ============================================================
// A2Z HORIZON — إدارة فريق العمل عبر الخادم (عقد الدعوات v3)
// v16.46.1: التدفق الخادمي الكامل — الخادم لا يسمح بإسناد مباشر:
// دعوة الموظف برقم هاتفه → رده هو (قبول/رفض) خلال 48 ساعة →
// دور موثق بموافقته → سحب الدور بمراجعة صريحة. هذا النمط هو نفسه
// Square/Toast عالمياً: صلاحيات بموافقة الموظف لا بتعيين صامت.
// المسارات: /merchant/my-tree (الفروع) + staff-team + staff-invite +
// staff-invitation-respond/cancel + remove-staff + revocation-review
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/endpoints.dart';
import '../../core/server_meta.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

/// تسمية عربية لدور وظيفي
String _roleLabel(String role) => switch (role) {
      'CASHIER' => 'كاشير',
      'SUPERVISOR' => 'مشرف فرع',
      'DRIVER' => 'كابتن توصيل',
      _ => role,
    };

IconData _roleIcon(String role) => switch (role) {
      'CASHIER' => Icons.point_of_sale_rounded,
      'SUPERVISOR' => Icons.supervisor_account_rounded,
      'DRIVER' => Icons.two_wheeler_rounded,
      _ => Icons.badge_rounded,
    };

/// تسمية عربية لحالة دعوة
String _statusLabel(String status) => switch (status) {
      'INVITED' => 'بانتظار رد الموظف',
      'ACCEPTED' => 'مقبول — عضو فريق',
      'DECLINED' => 'رفضها الموظف',
      'CANCELLED' => 'ألغيت من المالك',
      'REVOKED' => 'سُحبت بعد القبول',
      'EXPIRED' => 'منتهية',
      _ => status,
    };

class MerchantStaffServerView extends StatefulWidget {
  const MerchantStaffServerView({super.key});

  @override
  State<MerchantStaffServerView> createState() => _MerchantStaffServerViewState();
}

class _MerchantStaffServerViewState extends State<MerchantStaffServerView> {
  List<Map<String, dynamic>> _branches = [];
  Map<String, dynamic>? _team; // استجابة staff-team للفرع المحدد
  List<Map<String, dynamic>> _myInvitations = []; // دعوتي الوظيفية (وجهة الموظف)
  String? _selectedBranchId;
  bool _loading = true;
  bool _teamLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  void _bump() => setState(() {});

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // فروعي من شجرتي التجارية (my-tree): الفروع = محافظ MERCHANT_BRANCH
      final tree = await ApiClient.instance.get(Endpoints.merchantMyTree);
      final branches = <Map<String, dynamic>>[];
      if (tree['ok'] == true && tree['hqs'] is List) {
        for (final hq in (tree['hqs'] as List)) {
          if (hq is! Map) continue;
          for (final b in ((hq['branches'] as List?) ?? const [])) {
            if (b is! Map) continue;
            final id = (b['id'] ?? '').toString();
            if (id.isEmpty) continue;
            branches.add({
              'id': id,
              'name': (b['name'] ?? 'فرع').toString(),
              'activity': (b['activity'] ?? '').toString(),
              'city': (b['city'] ?? '').toString(),
            });
          }
        }
      }
      if (branches.isEmpty) {
        setState(() {
          _loading = false;
          _branches = [];
          _error = 'لا توجد فروع في شجرتك التجارية بعد — أنشئ فرعاً أولاً ثم أضف فريقه';
        });
        return;
      }
      _branches = branches;
      _selectedBranchId ??= _branches.first['id'] as String;
      // دعوتي الوظيفية (إن كنت موظفاً مدعواً في حسابات أخرى)
      unawaited(_loadMyInvitations());
      await _loadTeam();
      setState(() => _loading = false);
    } on ApiException catch (e) {
      setState(() {
        _loading = false;
        _error = ServerErrors.message(e);
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل شجرتك التجارية — تحقق من الاتصال بالخادم';
      });
    }
  }

  Future<void> _loadMyInvitations() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.staffInvitations);
      if (res['ok'] == true && res['invitations'] is List) {
        _myInvitations = (res['invitations'] as List).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
        if (mounted) _bump();
      }
    } catch (_) {
      // ليست أولوية قصوى — الدعوات تُعرض عند توفرها
    }
  }

  Future<void> _loadTeam() async {
    final bid = _selectedBranchId;
    if (bid == null) return;
    setState(() => _teamLoading = true);
    try {
      final res = await ApiClient.instance.get(
        Endpoints.staffTeam,
        queryParameters: {'branchWalletId': bid},
      );
      if (res['ok'] == true) {
        setState(() {
          _team = Map<String, dynamic>.from(res);
          _teamLoading = false;
        });
      } else {
        setState(() {
          _teamLoading = false;
          _error = (res['message'] ?? 'تعذر تحميل فريق الفرع').toString();
        });
      }
    } on ApiException catch (e) {
      setState(() {
        _teamLoading = false;
        _error = ServerErrors.message(e);
      });
    } catch (_) {
      setState(() {
        _teamLoading = false;
        _error = 'تعذر الوصول للخادم — أعد المحاولة';
      });
    }
  }

  // ==================== الإجراءات (كلها POST بمفاتيح idempotency) ====================

  /// إرسال دعوة جديدة أو إعادة إرسال دعوة منتهية/ملغاة.
  /// إعادة الإرسال تتطلب الرقم الكامل من جديد (الخادم يربط الدعوة بالهاتف)
  Future<void> _sendInvite({
    required String phone,
    required String role,
    Map<String, dynamic>? previous, // دعوة سابقة (إعادة إرسال)
  }) async {
    final bid = _selectedBranchId;
    if (bid == null) return;
    final body = <String, dynamic>{
      'branchWalletId': bid,
      'phone': phone,
      'role': role,
      'expectedRevision': previous == null ? 0 : (previous['revision'] as num?)?.toInt() ?? 0,
      'invitationId': previous == null ? null : (previous['invitationId'] ?? previous['id'] ?? '').toString(),
    };
    try {
      final res = await ApiClient.instance.post(
        Endpoints.staffInvite,
        data: body,
        idempotencyKey: ApiClient.generateIdempotencyKey(),
      );
      if (res['ok'] == true) {
        toast(context, 'أُرسلت الدعوة — أمام الموظف 48 ساعة للرد');
        await _loadTeam();
      } else {
        toast(context, (res['message'] ?? 'تعذر إرسال الدعوة').toString(), error: true);
      }
    } on ApiException catch (e) {
      // v16.46.5 (QA r2-08): رفض الخادم العام «لا يمكن إرسال دعوة لهذا الحساب»
      // كان يخفي السبب الحقيقي (الهاتف مسجل مسبقاً لحساب آخر — نفس ما يكشفه
      // مسار «إضافة موظف») — نكشفه هنا أيضاً ببحث محلي بالهاتف.
      if (!mounted) return;
      final app = context.read<AppState>();
      final reason = await _inviteRejectionReason(app, phone, ServerErrors.message(e));
      if (!mounted) return;
      toast(context, reason, error: true);
    } catch (_) {
      toast(context, 'تعذر الوصول للخادم — تحقق من الاتصال', error: true);
    }
  }

  /// سبب الرفض الحقيقي للدعوة إن كان الرقم مسجلاً لحساب آخر على هذا الجهاز
  /// (الخادم يرفضه برسالة عامة) — وإلا رسالة الخادم الأصلية كما هي.
  Future<String> _inviteRejectionReason(AppState app, String phone, String fallback) async {
    try {
      final existing = await app.repo.userByPhone(phone);
      if (existing != null) {
        if (app.me != null && existing.id == app.me!.id) {
          return 'رقم هاتفك نفسه — لا يمكنك دعوة نفسك إلى فريق الفرع؛ استخدم رقماً آخر للموظف';
        }
        return 'رقم الهاتف مسجل مسبقاً لحساب آخر — لا يمكن إرسال دعوة لهذا الحساب؛ استخدم «إضافة موظف» برقم مختلف';
      }
    } catch (_) {}
    return fallback;
  }

  Future<void> _cancelInvitation(Map<String, dynamic> inv) async {
    final bid = (inv['branchWalletId'] ?? _selectedBranchId ?? '').toString();
    try {
      final res = await ApiClient.instance.post(
        Endpoints.staffInvitationCancel,
        data: {
          'branchWalletId': bid,
          'invitationId': (inv['invitationId'] ?? inv['id'] ?? '').toString(),
          'expectedRevision': (inv['revision'] as num?)?.toInt() ?? 0,
        },
        idempotencyKey: ApiClient.generateIdempotencyKey(),
      );
      if (res['ok'] == true) {
        toast(context, 'أُلغيت الدعوة');
        await _loadTeam();
      } else {
        toast(context, (res['message'] ?? 'تعذر إلغاء الدعوة').toString(), error: true);
      }
    } on ApiException catch (e) {
      toast(context, ServerErrors.message(e), error: true);
    } catch (_) {
      toast(context, 'تعذر الوصول للخادم', error: true);
    }
  }

  /// رد الموظف على دعوته (قبول/رفض) — من صندوق دعواتي
  Future<void> _respondInvitation(Map<String, dynamic> inv, String decision) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.staffInvitationRespond,
        data: {
          'branchWalletId': (inv['branchWalletId'] ?? '').toString(),
          'invitationId': (inv['invitationId'] ?? inv['id'] ?? '').toString(),
          'expectedRevision': (inv['revision'] as num?)?.toInt() ?? 0,
          'decision': decision,
        },
        idempotencyKey: ApiClient.generateIdempotencyKey(),
      );
      if (res['ok'] == true) {
        toast(context, decision == 'ACCEPT' ? 'قبلت الدعوة — أصبحت عضواً في فريق الفرع' : 'رفضت الدعوة');
        await _loadMyInvitations();
      } else {
        toast(context, (res['message'] ?? 'تعذر تنفيذ الرد').toString(), error: true);
        await _loadMyInvitations();
      }
    } on ApiException catch (e) {
      toast(context, ServerErrors.message(e), error: true);
    } catch (_) {
      toast(context, 'تعذر الوصول للخادم', error: true);
    }
  }

  /// سحب دور عضو — مراجعة صريحة ثم إقرار (لا حركة مالية بأي خطوة)
  Future<void> _removeMember(Map<String, dynamic> member) async {
    final bid = _selectedBranchId;
    if (bid == null) return;
    final staffUserId = (member['userId'] ?? '').toString();
    final role = (member['role'] ?? '').toString();
    final name = (member['name'] ?? 'عضو الفريق').toString();
    // الخطوة 1: مراجعة السحب — نقرأ roleEntryId و expectedPrimaryCashier
    Map<String, dynamic>? review;
    try {
      final res = await ApiClient.instance.post(
        Endpoints.staffRevocationReview,
        data: {'branchWalletId': bid, 'staffUserId': staffUserId, 'role': role},
      );
      if (res['ok'] == true) {
        review = Map<String, dynamic>.from(res);
      } else {
        toast(context, (res['message'] ?? 'تعذر مراجعة السحب').toString(), error: true);
        return;
      }
    } on ApiException catch (e) {
      toast(context, ServerErrors.message(e), error: true);
      return;
    } catch (_) {
      toast(context, 'تعذر الوصول للخادم', error: true);
      return;
    }
    // الخطوة 2: إقرار صريح بالنطاق والدور المراد سحبه
    final roleEntryId = review['roleEntryId'] as String?;
    final expectedPrimaryCashier = (review['expectedPrimaryCashier'] as bool?) ?? false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سحب دور من الفريق'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('سيُسحب دور «${_roleLabel(role)}» من $name نهائياً على هذا الفرع.', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              expectedPrimaryCashier ? 'هذا العضو هو مسؤول الصندوق الأساسي للفرع — ستُزال مسؤوليته أيضاً.' : 'تُحفظ سجلاته المالية كما هي ولا أي حركة مالية هنا.',
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('أكّد السحب'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final res = await ApiClient.instance.post(
        Endpoints.removeStaff,
        data: {
          'branchWalletId': bid,
          'staffUserId': staffUserId,
          'role': role,
          'roleEntryId': roleEntryId,
          'expectedPrimaryCashier': expectedPrimaryCashier,
          'confirmRevocation': true,
        },
        idempotencyKey: ApiClient.generateIdempotencyKey(),
      );
      if (res['ok'] == true) {
        toast(context, 'سُحب الدور من $name');
        await _loadTeam();
      } else {
        toast(context, (res['message'] ?? 'تعذر سحب الدور — راجع الفريق').toString(), error: true);
        await _loadTeam();
      }
    } on ApiException catch (e) {
      toast(context, ServerErrors.message(e), error: true);
    } catch (_) {
      toast(context, 'تعذر الوصول للخادم', error: true);
    }
  }

  // ==================== الواجهة ====================

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'فريق العمل',
        subtitle: app.serverOnline ? 'دعوات موثقة بموافقة الموظف — إصدار النظام v3' : null,
      ),
      body: _loading
          ? const LoadingView(label: 'جارٍ تحميل شجرتك وفريقها…')
          : _error != null && _branches.isEmpty
              ? ErrorRetryCard(label: _error!, onRetry: _loadAll)
              : RefreshIndicator(
                  onRefresh: () async => _loadAll(),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      ..._myInvitationsSection(),
                      ..._branchesAndTeamSection(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
    );
  }

  /// صندوق «دعواتي الوظيفية» — يظهر فقط إن كان لي دعوة بانتظار ردي
  List<Widget> _myInvitationsSection() {
    final pending = _myInvitations.where((i) {
      final st = (i['status'] ?? '').toString();
      if (st != 'INVITED') return false;
      // المنتهية زمنياً تعرض كأرشيف لا كرد فعل
      final exp = DateTime.tryParse('${i['expiresAt'] ?? ''}');
      return exp == null || exp.isAfter(DateTime.now());
    }).toList();
    if (pending.isEmpty) return const [];
    return [
      SectionHead(
        icon: '',
        title: 'دعوات وظيفية بانتظار ردك (${pending.length})',
        sub: 'اقبل لتصبح عضواً في فريق الفرع برقم هاتفك الموثق',
      ),
      ...pending.map((inv) {
        final role = (inv['role'] ?? '').toString();
        final branchName = (inv['branchName'] ?? '').toString();
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: A2Z.infoOf(context).withValues(alpha: 0.4))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Icon(_roleIcon(role), size: 22, color: A2Z.primaryOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('دعوة ${_roleLabel(role)} — $branchName', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                        Text('آخر 4 أرقام: ••••${(inv['phoneHint'] ?? '').toString()}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context), padding: const EdgeInsets.symmetric(vertical: 10)),
                      onPressed: () => _respondInvitation(inv, 'ACCEPT'),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('أقبل الدعوة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context), side: BorderSide(color: A2Z.destructiveOf(context)), padding: const EdgeInsets.symmetric(vertical: 10)),
                      onPressed: () => _respondInvitation(inv, 'DECLINE'),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('أرفض', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        );
      }),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> _branchesAndTeamSection() {
    if (_error != null && _branches.isEmpty) return const [];
    return [
      // اختيار الفرع — منسدلة التوحيد المعتمدة
      SectionHead(icon: '', title: 'الفرع', sub: 'فريق كل فرع يُدار على حدة'),
      DropdownButtonFormField<String>(
        key: ValueKey('staff-branch-$_selectedBranchId'),
        initialValue: _selectedBranchId,
        isExpanded: true,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: 'فرع الفريق',
          prefixIcon: const Icon(Icons.storefront_outlined, size: 18),
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        items: _branches
            .map((b) => DropdownMenuItem(
                  value: b['id'] as String,
                  child: Text('${b['name']}${(b['city'] ?? '').toString().isEmpty ? '' : ' — ${b['city']}'}', overflow: TextOverflow.ellipsis),
                ))
            .toList(),
        onChanged: (v) {
          if (v == null || v == _selectedBranchId) return;
          _selectedBranchId = v;
          _team = null;
          _loadTeam();
          _bump();
        },
      ),
      const SizedBox(height: 16),
      if (_teamLoading)
        const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: LoadingView(label: 'جارٍ تحميل الفريق…'))
      else if (_team != null) ..._teamSection(),
    ];
  }

  List<Widget> _teamSection() {
    final team = _team!;
    final members = (team['members'] as List? ?? []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final invitations = (team['invitations'] as List? ?? []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final allowedRoles = (team['allowedRoles'] as List? ?? const []).map((r) => r.toString()).toList();
    final branchName = (team['branchName'] ?? 'الفرع').toString();

    // فصل الأعضاء الحاليين عن الدعوات الجارية
    final activeMembers = <Map<String, dynamic>>[];
    final pendingInvites = <Map<String, dynamic>>[];
    final lapsedInvites = <Map<String, dynamic>>[];
    for (final m in members) {
      activeMembers.add(m);
    }
    for (final inv in invitations) {
      final st = (inv['status'] ?? '').toString();
      if (st == 'INVITED') {
        final exp = DateTime.tryParse('${inv['expiresAt'] ?? ''}');
        (exp != null && exp.isAfter(DateTime.now()) ? pendingInvites : lapsedInvites).add(inv);
      } else if (st == 'ACCEPTED') {
        // العضو المقبول موجود في members أصلاً — لا تكرار
      } else {
        lapsedInvites.add(inv);
      }
    }

    return [
      // ترويسة الفريق
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: A2Z.royalBlueGradient,
          borderRadius: BorderRadius.circular(18),
          boxShadow: A2ZShadow.card(context),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: const Icon(Icons.people_alt_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('فريق $branchName', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                const SizedBox(height: 2),
                Text('${activeMembers.length} عضو • ${pendingInvites.length} دعوة قيد الرد', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
              ],
            ),
          ),
          if (allowedRoles.isNotEmpty)
            Tooltip(
              message: 'دعوة موظف جديد برقم هاتفه — يرد خلال 48 ساعة',
              child: ElevatedButton.icon(
                onPressed: () => _showInviteSheet(allowedRoles),
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('دعوة موظف', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),

      if (activeMembers.isEmpty && pendingInvites.isEmpty)
        EmptyState(
          icon: '',
          title: 'لا فريق بعد في هذا الفرع',
          sub: 'ابدأ بدعوة كاشير أو مشرف أو كابتن برقم هاتفه — الدور يُوثق بموافقته هو',
        ),

      // الأعضاء الحاليون
      if (activeMembers.isNotEmpty) ...[
        SectionHead(icon: '', title: 'الأعضاء (${activeMembers.length})', sub: 'أدوار موثقة بموافقة كل عضو'),
        ...activeMembers.map((m) => _memberCard(m)),
        const SizedBox(height: 16),
      ],

      // الدعوات الجارية
      if (pendingInvites.isNotEmpty) ...[
        SectionHead(icon: '', title: 'دعوات بانتظار الرد (${pendingInvites.length})', sub: 'تنتهي تلقائياً بعد 48 ساعة من إرسالها'),
        ...pendingInvites.map((inv) => _invitationCard(inv, isPending: true)),
        const SizedBox(height: 16),
      ],

      // أرشيف الدعوات المنتهية
      if (lapsedInvites.isNotEmpty) ...[
        SectionHead(icon: '', title: 'دعوات سابقة (${lapsedInvites.length})', sub: 'مرفوضة أو ملغاة أو منتهية — يمكن إعادة إرسالها'),
        ...lapsedInvites.map((inv) => _invitationCard(inv, isPending: false)),
      ],
    ];
  }

  Widget _memberCard(Map<String, dynamic> m) {
    final role = (m['role'] ?? '').toString();
    final name = (m['name'] ?? 'عضو').toString();
    final isPrimary = m['isPrimaryCashier'] == true;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: A2Z.royalSoft,
          child: Text(name.isNotEmpty ? name.characters.first : '؟', style: const TextStyle(color: A2Z.primary, fontWeight: FontWeight.w600, fontSize: 16)),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
        subtitle: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_roleIcon(role), size: 13, color: A2Z.primaryOf(context)),
            const SizedBox(width: 4),
            Text(_roleLabel(role), style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
            if (isPrimary) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(6)),
                child: Text('مسؤول الصندوق', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: A2Z.okOf(context))),
              ),
            ],
          ],
        ),
        trailing: IconButton(
          tooltip: 'سحب الدور من الفرع',
          icon: Icon(Icons.person_remove_outlined, size: 20, color: A2Z.destructiveOf(context)),
          onPressed: () => _removeMember(m),
        ),
      ),
    );
  }

  Widget _invitationCard(Map<String, dynamic> inv, {required bool isPending}) {
    final role = (inv['role'] ?? '').toString();
    final status = (inv['status'] ?? '').toString();
    final phoneHint = (inv['phoneHint'] ?? '').toString();
    final tone = switch (status) {
      'INVITED' => 'info',
      'ACCEPTED' => 'ok',
      'DECLINED' || 'REVOKED' => 'bad',
      _ => 'mute',
    };
    // الوقت المتبقي للدعوة الحية
    String remaining = '';
    if (isPending) {
      final exp = DateTime.tryParse('${inv['expiresAt'] ?? ''}');
      if (exp != null) {
        final left = exp.difference(DateTime.now());
        if (left.isNegative) {
          remaining = 'انتهت الآن';
        } else if (left.inHours > 0) {
          remaining = 'متبقٍ ${left.inHours} ساعة ${left.inMinutes % 60} دقيقة';
        } else {
          remaining = 'متبقٍ ${left.inMinutes} دقيقة';
        }
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isPending ? A2Z.infoOf(context).withValues(alpha: 0.35) : Colors.transparent),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(_roleIcon(role), size: 20, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('دعوة ${_roleLabel(role)} — ••••$phoneHint', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              StatusChip(_statusLabel(status), tone: tone, small: true),
            ]),
            if (remaining.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(remaining, style: TextStyle(fontSize: 11, color: A2Z.warnOf(context), fontWeight: FontWeight.w700)),
              ),
            if (isPending) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context), side: BorderSide(color: A2Z.destructiveOf(context)), padding: const EdgeInsets.symmetric(vertical: 8)),
                onPressed: () {
                  showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('إلغاء الدعوة؟'),
                      content: Text('يمكنك إعادة إرسالها لاحقاً برقم الهاتف نفسه.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('إلغاء الدعوة'),
                        ),
                      ],
                    ),
                  ).then((yes) {
                    if (yes == true) _cancelInvitation(inv);
                  });
                },
                icon: const Icon(Icons.cancel_outlined, size: 16),
                label: const Text('إلغاء الدعوة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ] else ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: A2Z.primaryOf(context), side: BorderSide(color: A2Z.primaryOf(context)), padding: const EdgeInsets.symmetric(vertical: 8)),
                onPressed: () {
                  // إعادة الإرسال: نفس الدعوة (revision/id) مع إعادة إدخال الهاتف الكامل
                  _showInviteSheet(const ['CASHIER', 'SUPERVISOR', 'DRIVER'], reinvite: inv);
                },
                icon: const Icon(Icons.replay_rounded, size: 16),
                label: const Text('إعادة إرسال الدعوة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// ورقة دعوة موظف — الهاتف + الدور، بإرسال موثق على الخادم.
  /// [reinvite]: دعوة سابقة منتهية تُعاد برقم هاتفها مجدداً
  void _showInviteSheet(List<String> allowedRoles, {Map<String, dynamic>? reinvite}) {
    final phoneCtrl = TextEditingController();
    String role = allowedRoles.contains('CASHIER') ? 'CASHIER' : allowedRoles.first;
    bool busy = false;
    String? phoneError;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      reinvite == null ? 'دعوة موظف إلى الفريق' : 'إعادة إرسال دعوة',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: A2Z.inkOf(ctx)),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'إغلاق', onPressed: busy ? null : () => Navigator.pop(ctx)),
                ]),
                const SizedBox(height: 4),
                Text(
                  'حساب الموظف يجب أن يكون موثقاً (KYC) وبرقم هاتف مفعّل — الدور يُوثق بموافقته هو خلال 48 ساعة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx), height: 1.6),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: phoneCtrl,
                  enabled: !busy,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 15,
                  decoration: InputDecoration(
                    labelText: 'رقم هاتف الموظف (4-15 رقماً)',
                    prefixIcon: const Icon(Icons.phone_android_rounded),
                    hintText: 'مثال: 771234567',
                    counterText: '',
                    errorText: phoneError,
                    errorMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('invite-role-$role'),
                  initialValue: role,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'الدور الوظيفي',
                    prefixIcon: Icon(_roleIcon(role), size: 18),
                    filled: true,
                    fillColor: A2Z.softBgOf(ctx),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  items: allowedRoles
                      .map((r) => DropdownMenuItem(
                            value: r,
                            child: Row(children: [
                              Icon(_roleIcon(r), size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text(_roleLabel(r))),
                            ]),
                          ))
                      .toList(),
                  onChanged: busy ? null : (v) => setSheet(() => role = v ?? role),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: A2Z.primary, padding: const EdgeInsets.symmetric(vertical: 12)),
                  onPressed: busy
                      ? null
                      : () async {
                          final phone = phoneCtrl.text.trim();
                          if (phone.length < 4 || phone.length > 15) {
                            setSheet(() => phoneError = 'أدخل رقماً صالحاً من 4 إلى 15 رقماً');
                            return;
                          }
                          setSheet(() {
                            busy = true;
                            phoneError = null;
                          });
                          // الإرسال على الخادم ثم إغلاق الورقة وإعادة تحميل الفريق
                          await _sendInvite(phone: phone, role: role, previous: reinvite);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(busy ? 'جارٍ إرسال الدعوة…' : 'إرسال الدعوة', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
