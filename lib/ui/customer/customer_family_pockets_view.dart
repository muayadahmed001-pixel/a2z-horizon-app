// ============================================================
// A2Z HORIZON — شاشة مركز العائلة والجيوب العائلية عبر الدول
// مطابقة دقيقة 1:1 لـ FamilyTab في Next.js (client-family-bills.tsx)
// إدارة المجموعات العائلية + سقوف الإنفاق الشهرية + التغذية عبر المقاصة 1103
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

/// رسالة خطأ ودية: يعرض نص الاستثناء فقط إذا كان رسالة نظام عربية، وإلا رسالة عامة
String _friendlyError(Object e, {String fallback = 'تعذر إتمام العملية — حاول مرة أخرى'}) {
  final msg = e.toString().replaceFirst('Exception: ', '').trim();
  final isSystemMessage = RegExp(r'[\u0600-\u06FF]').hasMatch(msg) && msg.length <= 160;
  return isSystemMessage ? msg : fallback;
}

class CustomerFamilyPocketsView extends StatefulWidget {
  final VoidCallback? onBack;

  const CustomerFamilyPocketsView({super.key, this.onBack});

  @override
  State<CustomerFamilyPocketsView> createState() => _CustomerFamilyPocketsViewState();
}

class _CustomerFamilyPocketsViewState extends State<CustomerFamilyPocketsView> {
  bool _isLoading = true;
  bool _loadError = false;
  bool _showCreateGroup = false;
  final TextEditingController _groupNameCtrl = TextEditingController();
  int? _activeAddMemberGroupId;
  bool _isManagedMemberMode = false;
  /// صلة القرابة المختارة لعضو جديد (REQ العميل 30/11)
  String _memberRelationship = '';
  static const List<String> kFamilyRelationships = ['أخ', 'أخت', 'ابن', 'ابنة', 'زوجة', 'أب', 'أم'];
  final TextEditingController _memberPhoneCtrl = TextEditingController();
  final TextEditingController _managedNameCtrl = TextEditingController();
  final TextEditingController _managedPasswordCtrl = TextEditingController();

  List<FamilyGroup> _groups = [];
  final Map<int, List<FamilyMemberView>> _membersMap = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _groupNameCtrl.dispose();
    _memberPhoneCtrl.dispose();
    _managedNameCtrl.dispose();
    _managedPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    try {
      final groups = await app.repo.allFamilyGroupsForUser(me.id);
      final Map<int, List<FamilyMemberView>> members = {};

      for (final g in groups) {
        final mList = await app.repo.familyMembersWithLimits(g.id);
        members[g.id] = mList;
      }

      if (mounted) {
        setState(() {
          _groups = groups;
          _membersMap.clear();
          _membersMap.addAll(members);
          _isLoading = false;
        });
      }
    } catch (_) {
      // خطأ مرئي للمستخدم بدل قائمة فارغة صامتة
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = true;
        });
        toast(context, 'تعذر تحميل البيانات', error: true);
      }
    }
  }

  Future<void> _createGroup() async {
    final name = _groupNameCtrl.text.trim();
    if (name.isEmpty) return;
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    try {
      await app.repo.createFamily(me.id, name);
      _groupNameCtrl.clear();
      setState(() => _showCreateGroup = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم إنشاء المجموعة العائلية بنجاح'),
            backgroundColor: A2Z.ok,
          ),
        );
      }
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendlyError(e, fallback: 'تعذر إنشاء المجموعة — حاول مرة أخرى')), backgroundColor: A2Z.destructive),
        );
      }
    }
  }

  Future<void> _addMember(int groupId) async {
    final phone = _memberPhoneCtrl.text.trim();
    if (phone.isEmpty || _memberRelationship.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اختر صلة القرابة وأدخل الرقم')));
      return;
    }
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    try {
      final info = await app.repo.addFamilyMember(me.id, groupId, phone, relationship: _memberRelationship);
      _memberPhoneCtrl.clear();
      setState(() => _activeAddMemberGroupId = null);
      if (mounted) {
        final verified = info['verified'] == true;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(children: [
              Icon(verified ? Icons.verified_rounded : Icons.family_restroom_rounded, color: verified ? A2Z.okOf(context) : A2Z.warnOf(context)),
              const SizedBox(width: 8),
              Text(verified ? 'عضو موثق' : 'عضو غير موثق', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ]),
            content: Text(
              verified
                  ? 'المستخدم الذي اخترته موثق (${info['name']}) — يمكنك التغذية إلى حسابه فوراً بعد قبوله الدعوة، ويستطيع التغذية والاسترداد من أي قناة.'
                  : 'العضو (${info['name']}) غير موثق — تغذيته من الحساب العائلي فقط، ولا يستطيع الاسترداد النقدي حتى يوثّق حسابه (بطاقة/جواز/رخصة + سيلفي).',
              style: const TextStyle(height: 1.6, fontSize: 13),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تم'))],
          ),
        );
      }
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendlyError(e, fallback: 'تعذر إضافة العضو — تحقق من الرقم وحاول مرة أخرى')), backgroundColor: A2Z.destructive),
        );
      }
    }
  }

  Future<void> _createManagedMember(int groupId) async {
    final name = _managedNameCtrl.text.trim();
    final phone = _memberPhoneCtrl.text.trim();
    var pass = _managedPasswordCtrl.text.trim();
    if (phone.isEmpty || _memberRelationship.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم الهاتف واختر صلة القرابة')));
      return;
    }
    if (name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب اسم الفرد (اسمين على الأقل)')));
      return;
    }
    if (pass.isEmpty) pass = 'A2Z${DateTime.now().millisecondsSinceEpoch % 100000}';
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    final res = await app.repo.createManagedFamilyMember(
      headUserId: me.id,
      groupId: groupId,
      name: name,
      password: pass,
      phone: phone,
      relationship: _memberRelationship,
    );

    if (mounted) {
      if (res.ok) {
        _managedNameCtrl.clear();
        _managedPasswordCtrl.clear();
        setState(() => _activeAddMemberGroupId = null);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(children: [
              Icon(Icons.family_restroom_rounded, color: A2Z.primaryOf(context)),
              SizedBox(width: 8),
              Text('حساب عائلي مؤقت', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ]),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('سيصله: «لديك حساب عائلي — قم بتثبيت منصة A2Z وسجّل الدخول برقم هاتفك والكلمة المؤقتة ثم غيّرها».', style: TextStyle(height: 1.55, fontSize: 12.5)),
                const SizedBox(height: 10),
                Text('الهاتف: ${res.data['phone'] ?? phone}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('الكلمة المؤقتة: ${res.data['tempPassword'] ?? pass}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text('القيود: مشتريات ومصروف فقط • لا استرداد نقدي • التغذية منك وحداً حتى يوثّق', style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), height: 1.5)),
              ],
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تم'))],
          ),
        );
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.destructive));
      }
    }
  }

  String info(OpResult r, String key) => '${r.data[key] ?? ''}';

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مركز العائلة والجيوب المشتركة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          // v15.4.2: وراثة الثيم المركزي — كانت بيضاء صلبة تنفجر في الوضع الليلي
          elevation: 0.5,
          leading: widget.onBack != null
              ? IconButton(
                  tooltip: 'رجوع',
                  icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                  onPressed: widget.onBack,
                )
              : null,
          actions: [
            TextButton.icon(
              onPressed: () => setState(() => _showCreateGroup = !_showCreateGroup),
              icon: Icon(_showCreateGroup ? Icons.close : Icons.add, size: 18),
              label: Text(
                _showCreateGroup ? 'إلغاء' : 'مجموعة جديدة',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
              onPressed: _loadData,
            ),
          ],
        ),
        body: _isLoading
            // v16.46.3: هيكل قائمة بدل الدوار (بطاقات المجموعات معروفة الشكل)
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                child: A2ZSkeletonList(count: 3),
              )
            : RefreshIndicator(
                onRefresh: _loadData,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  children: [
                    // بانر المقدمة الملكي
                    _buildIntroBanner(),

                    // نموذج إنشاء مجموعة جديدة
                    if (_showCreateGroup) ...[
                      const SizedBox(height: 14),
                      _buildCreateGroupCard(),
                    ],

                    const SizedBox(height: 16),

                    // قائمة المجموعات العائلية
                    if (_loadError)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: _loadData),
                      )
                    else if (_groups.isEmpty)
                      _buildEmptyState()
                    else
                      ..._groups.map((g) => _buildGroupCard(g)),
                  ],
                ),
              ),
      ),
    );
  }

  // بانر المقدمة الملكي
  Widget _buildIntroBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: A2ZShadow.card(context),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.family_restroom_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مركز العائلة عبر الدول', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                  'غذِّ أفراد عائلتك في أي دولة ضمن سقوف شهرية مريحة وبحماية المقاصة الدولية 1103.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // كرت إنشاء مجموعة
  Widget _buildCreateGroupCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.stars_rounded, color: A2Z.primaryOf(context), size: 20),
              const SizedBox(width: 8),
              Text('إنشاء مجموعة عائلية جديدة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: A2Z.inkOf(context))),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _groupNameCtrl,
            decoration: const InputDecoration(
              labelText: 'اسم المجموعة العائلية',
              hintText: 'مثال: عائلة اليماني أو أسرة الرياض',
              prefixIcon: Icon(Icons.groups_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: A2Z.primaryOf(context),
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _createGroup,
            child: const Text('إنشاء المجموعة', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // كرت المجموعة العائلية
  Widget _buildGroupCard(FamilyGroup g) {
    // v16.46.3 (أداء): البطاقة تقرأ me فقط — select يعيد بناءها عند تغيّر
    // المستخدم لا عند كل notifyListeners (سلة/أرصدة/استطلاع) كما كان watch يفعل
    final me = context.select<AppState, User?>((s) => s.me);
    final isHead = me != null && g.headUserId == me.id;
    final members = _membersMap[g.id] ?? [];
    final isAddingThis = _activeAddMemberGroupId == g.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس المجموعة
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF1976D2), Color(0xFF0D47A1)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.family_restroom_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: A2Z.inkOf(context))),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text('${members.length} أفراد', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                        if (isHead) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(color: A2Z.infoSoftOf(context), borderRadius: BorderRadius.circular(6)),
                            child: Text('أنت رب العائلة', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: A2Z.brandTextOf(context))),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (isHead)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: A2Z.primaryOf(context),
                    side: BorderSide(color: A2Z.primaryOf(context)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    setState(() {
                      _activeAddMemberGroupId = isAddingThis ? null : g.id;
                      _memberPhoneCtrl.clear();
                    });
                  },
                  icon: Icon(isAddingThis ? Icons.close : Icons.person_add_rounded, size: 16),
                  label: Text(isAddingThis ? 'إلغاء' : '+ فرد', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
            ],
          ),

          // نموذج إضافة فرد (مسجل أو تابع مقيد)
          if (isAddingThis) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<bool>(
                    key: ValueKey('family-add-member-mode-$_isManagedMemberMode'),
                    initialValue: _isManagedMemberMode,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'طريقة إضافة الفرد',
                      prefixIcon: const Icon(Icons.person_add_rounded, size: 18),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: false,
                        child: Row(children: [
                          Icon(Icons.phone_iphone_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('هاتف مسجل')),
                        ]),
                      ),
                      DropdownMenuItem(
                        value: true,
                        child: Row(children: [
                          Icon(Icons.manage_accounts_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('حساب تابع مقيد')),
                        ]),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _isManagedMemberMode = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  // ===== صلة القرابة (إلزامية) — دورة 25: كانت شرائح — قائمة منسدلة =====
                  DropdownButtonFormField<String>(
                    key: ValueKey('family-relationship-$_memberRelationship'),
                    initialValue: _memberRelationship,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'صلة القرابة',
                      hintText: 'اختر صلة القرابة',
                      prefixIcon: const Icon(Icons.family_restroom_rounded, size: 18),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      for (final r in kFamilyRelationships)
                        DropdownMenuItem(
                          value: r,
                          child: Text(r),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _memberRelationship = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (!_isManagedMemberMode) ...[
                    Text('إضافة فرد مسجل برقم هاتفه — الموثق يقبل التغذية فوراً، وغير الموثق يُغذّى من العائلة فقط', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: A2Z.okOf(context))),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _memberPhoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              hintText: 'مثال: 770000004',
                              isDense: true,
                              prefixIcon: Icon(Icons.phone_iphone_rounded, size: 18),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: A2Z.ok,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => _addMember(g.id),
                          child: const Text('إضافة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ],
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: A2Z.primaryOf(context).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        'لدى الفرد لا حساب في المنصة — أدخل رقمه واسمه وستُنشأ له محفظة عائلية مؤقتة وتصله رسالة: «لديك حساب عائلي — قم بتثبيت المنصة». القيود: مشتريات ومصروف فقط • لا استرداد نقدي • التغذية منك وحدك.',
                        style: TextStyle(fontSize: 10.5, color: A2Z.primaryOf(context), fontWeight: FontWeight.w600, height: 1.5),
                      ),
                    ),
                    TextField(
                      controller: _managedNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم الفرد (اسمين على الأقل)',
                        isDense: true,
                        prefixIcon: Icon(Icons.badge_outlined, size: 18),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _memberPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'رقم هاتف الفرد',
                        hintText: 'مثال: 770000010',
                        isDense: true,
                        prefixIcon: Icon(Icons.phone_iphone_rounded, size: 18),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _managedPasswordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'كلمة مرور مؤقتة (تُولَّد تلقائياً إن تُركت فارغة)',
                        isDense: true,
                        prefixIcon: Icon(Icons.lock_outline, size: 18),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _createManagedMember(g.id),
                      child: const Text('إنشاء الحساب العائلي المؤقت وإرسال الرسالة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const Divider(height: 24),

          // قائمة الأفراد
          if (members.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text('لا يوجد أفراد مسجلون في هذه المجموعة بعد', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 12)),
              ),
            )
          else
            ...members.map((m) => _buildMemberTile(g, m, isHead)),
        ],
      ),
    );
  }

  // كرت الفرد مع شريط الإنفاق والأزرار
  Widget _buildMemberTile(FamilyGroup g, FamilyMemberView m, bool isHead) {
    final pct = (m.monthlyUsd / (m.monthlyLimitUsd > 0 ? m.monthlyLimitUsd : 1.0)) * 100.0;
    final isHigh = pct > 85.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: m.isFamilyRestricted
                        ? [A2Z.gradA, A2Z.gradC]
                        : (m.isVerified
                            ? [A2Z.success, A2Z.ok]
                            : [const Color(0xFF64748B), const Color(0xFF475569)]),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  m.name.isNotEmpty ? m.name.characters.first : '؟',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.relationship != null && m.relationship!.isNotEmpty ? '${m.name} (${m.relationship})' : m.name,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: A2Z.inkOf(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${m.country} • ${m.phone}',
                      style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context), fontFamily: 'A2Z'),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: m.isFamilyRestricted
                      ? A2Z.primaryOf(context).withValues(alpha: 0.12)
                      : (m.isVerified ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  m.isFamilyRestricted
                      ? 'مؤقت — غير موثق'
                      : (m.isVerified ? 'موثق' : 'غير موثق'),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: m.isFamilyRestricted
                        ? A2Z.primaryOf(context)
                        : (m.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context)),
                  ),
                ),
              ),
              if (isHead) ...[
                const SizedBox(width: 6),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(context),
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    minimumSize: const Size(56, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                  onPressed: () => _showFundMemberModal(m),
                  child: const Text('تغذية', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
                if (m.isFamilyRestricted || !m.isVerified) ...[
                  const SizedBox(width: 4),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.destructiveOf(context),
                      side: BorderSide(color: A2Z.destructiveOf(context)),
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showReclaimMemberModal(m),
                    child: const Text('استرداد', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ],
            ],
          ),

          const SizedBox(height: 6),
          // قاعدة الفرد (REQ العميل 30/11)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              m.isFamilyRestricted
                  ? 'يُغذّى منك فقط • لا يستطيع الاسترداد النقدي • مصروف ومشتريات فقط'
                  : (m.isVerified
                      ? 'موثق — يقبل التغذية من أي قناة ويستطيع الاسترداد النقدي'
                      : 'غير موثق — تغذيته من العائلة فقط حتى يوثّق (بطاقة/جواز/رخصة + سيلفي)'),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.5,
                color: m.isFamilyRestricted ? A2Z.primaryOf(context) : (m.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context)),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // شريط نسبة استهلاك السقف الشهري
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (pct / 100.0).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: A2Z.lineOf(context),
              valueColor: AlwaysStoppedAnimation<Color>(
                isHigh ? A2Z.destructiveOf(context) : A2Z.primaryOf(context),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'استهلاك الشهر: ${Money.fmtInt(m.monthlyUsd.toInt())}\$ من حد ${Money.fmtInt(m.monthlyLimitUsd.toInt())}\$ (بالدولار)',
                style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context), fontFamily: 'A2Z'),
              ),
              Text(
                '${pct.clamp(0, 100).toInt()}%',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'A2Z',
                  color: isHigh ? A2Z.destructiveOf(context) : A2Z.inkSoftOf(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // نافذة تغذية فرد العائلة
  Future<void> _showFundMemberModal(FamilyMemberView member) async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    final allPockets = await app.repo.pockets(me.id);
    final pockets = allPockets.where((p) => p.currency != null).toList();
    if (pockets.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد جيوب نقدية متاحة للتمويل')),
        );
      }
      return;
    }

    if (!mounted) return;
    int selectedPocketId = pockets.first.id;
    // v16.46.5 (QA العائلة): الحقل يبدأ فارغاً — كانت القيمة المبدئية «100»
    // تجعل ضغط المبالغ السريعة (+100) بلا أثر مرئي؛ الآن يملؤها الاختيار.
    final amtCtrl = TextEditingController();
    bool showReceipt = false;
    String receiptCode = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final curPocket = pockets.firstWhere((p) => p.id == selectedPocketId, orElse: () => pockets.first);
          final cur = curPocket.currency ?? 'YER';

          if (showReceipt) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: A2Z.okSoftOf(context),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.check_circle_rounded, color: A2Z.okOf(context), size: 40),
                    ),
                    const SizedBox(height: 14),
                    Text('وصلت التغذية العائلية بنجاح', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: A2Z.inkOf(ctx))),
                    const SizedBox(height: 6),
                    Text('رقم القيد الرسمي: $receiptCode', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontFamily: 'A2Z')),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(ctx),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.lineOf(ctx)),
                      ),
                      child: Column(
                        children: [
                          _receiptRow('المستفيد', member.name),
                          const Divider(height: 12),
                          _receiptRow('المبلغ المودع', formatMoney(Money.parseCur(amtCtrl.text, cur: cur), cur)),
                          const Divider(height: 12),
                          _receiptRow('الحساب الوسيط', '1103 مقاصة دولية وتسويات عائلية'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _loadData();
                      },
                      child: const Text('تم — إغلاق الإيصال', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.monetization_on_rounded, color: A2Z.primaryOf(context), size: 24),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('تغذية محفظة ${member.name}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        IconButton(tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 6),
                    Text(
                      'السقف اليومي المتاح: ${member.dailyLimitUsd.toInt()}\$ • الشهري: ${member.monthlyLimitUsd.toInt()}\$',
                      style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                    ),
                    const SizedBox(height: 14),

                    // اختيار الجيب المصدر
                    const Text('من جيبك النقدي:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: selectedPocketId,
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                      items: pockets.map((p) {
                        return DropdownMenuItem<int>(
                          value: p.id,
                          child: Text('جيب ${p.currency} (الرصيد: ${formatMoney(p.balance, p.currency ?? '')})'),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setModalState(() => selectedPocketId = val);
                      },
                    ),

                    const SizedBox(height: 14),

                    // إدخال المبلغ
                    TextField(
                      controller: amtCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'المبلغ المراد تحويله',
                        hintText: 'مثال: 1000',
                        suffixText: cur,
                        prefixIcon: const Icon(Icons.payments_rounded),
                        border: const OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // مبالغ سريعة
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [50, 100, 250, 500].map((v) {
                        return InkWell(
                          onTap: () {
                            setModalState(() => amtCtrl.text = v.toString());
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: A2Z.infoSoftOf(context),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                            ),
                            child: Text('+$v', style: TextStyle(fontWeight: FontWeight.bold, color: A2Z.primaryOf(context), fontSize: 12)),
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 14),

                    // بانر المقاصة الدولية 1103
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.infoSoftOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.infoOf(context)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.public_rounded, color: A2Z.infoOf(context), size: 22),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('مسار المقاصة الدولية 1103', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: A2Z.infoOf(context))),
                                Text(
                                  'يمر التحويل عبر حساب المقاصة والتسويات الدولية مع التحقق اللحظي من السقوف والعقوبات.',
                                  style: TextStyle(fontSize: 10.5, color: A2Z.infoOf(context)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        // الوحدات الصغرى (0.01) — النص 1000 يعني 1,000 ر.ي (كان يُرسل 1000 وحدة = 10 ر.ي)
                        final amt = Money.parseCur(amtCtrl.text, cur: cur);
                        if (amt <= 0) {
                          // v16.46.5 (QA العائلة): التغذية الراجعة داخل الورقة نفسها —
                          // SnackBar على سقالة الصفحة تبقى مغطاة بالورقة فلا تُرى (لا رد فعل إطلاقاً)
                          toast(ctx, 'الرجاء إدخال مبلغ صحيح أكبر من صفر', error: true);
                          return;
                        }

                        final res = await app.eng.familyFund(
                          headUserId: me.id,
                          memberUserId: member.userId,
                          amount: amt,
                          fromPocketId: selectedPocketId,
                        );

                        if (!ctx.mounted) return;
                        if (res.ok) {
                          final eCode = (res.data['entryNumber'] as String?) ?? 'JE-1103';
                          setModalState(() {
                            showReceipt = true;
                            receiptCode = eCode;
                          });
                        } else {
                          // النتيجة الحقيقية بمبلغها (مثل: رصيدك غير كافٍ — المتاح …)
                          toast(ctx, res.message, error: true);
                        }
                      },
                      child: const Text('تأكيد التغذية الفورية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showReclaimMemberModal(FamilyMemberView member) async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    final amtCtrl = TextEditingController(text: '5000');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('استرداد رصيد من ${member.name}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  IconButton(tooltip: 'إغلاق', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.badSoftOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.35)),
                ),
                child: Text(
                  'يحق لرب الأسرة استرداد الأموال من الحسابات التابعة المقيدة والأعضاء غير الموثقين لحمايتها.',
                  style: TextStyle(fontSize: 11, color: A2Z.destructiveOf(context)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'المبلغ المطلوب استرداده',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.destructiveOf(context),
                  foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  // الوحدات الصغرى (0.01) — تصحيح: كان يُرسل رقم صحيحاً كوحدات صغرى (100× أصغر)
                  final amt = Money.parseCur(amtCtrl.text);
                  if (amt <= 0) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('الرجاء إدخال مبلغ صحيح أكبر من صفر')),
                    );
                    return;
                  }
                  final res = await app.eng.familyWithdraw(
                    headUserId: me.id,
                    memberUserId: member.userId,
                    amount: amt,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (res.ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)),
                    );
                    _loadData();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message), backgroundColor: A2Z.destructive),
                    );
                  }
                },
                child: const Text('تأكيد الاسترداد لمحفظتك', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: A2Z.inkOf(context))),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          Icon(Icons.family_restroom_rounded, size: 52, color: A2Z.ink3Of(context)),
          const SizedBox(height: 12),
          Text('لا توجد مجموعات عائلية حتى الآن', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: A2Z.inkSoftOf(context))),
          const SizedBox(height: 6),
          Text(
            'أنشئ مجموعة عائلية وأضف أفراد أسرتك في أي دولة لتغذية محافظهم.',
            style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: A2Z.primaryOf(context),
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => setState(() => _showCreateGroup = true),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('إنشاء مجموعة عائلية الآن'),
          ),
        ],
      ),
    );
  }
}
