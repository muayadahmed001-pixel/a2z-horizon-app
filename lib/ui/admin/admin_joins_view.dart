// ============================================================
// A2Z HORIZON — طلبات الانضمام التجاري (Screen 17)
// مطابقة كاملة 1:1 مع Next.js (admin-portal.tsx JoinsAdmin)
// شاشة الأنشطة «انضم بنشاطك»: مراجعة بيانات المنشأة +
// اعتماد ينشئ الحساب والمحفظة والمركز والفرع والمتجر دفعة واحدة
// مع عارض صورة السجل التجاري وتأكيد الإجراء
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class AdminJoinsView extends StatefulWidget {
  final VoidCallback? onBack;
  const AdminJoinsView({super.key, this.onBack});

  @override
  State<AdminJoinsView> createState() => _AdminJoinsViewState();
}

class _AdminJoinsViewState extends State<AdminJoinsView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('طلبات الانضمام التجاري (انضم بنشاطك)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        leading: widget.onBack != null
            ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: widget.onBack)
            : null,
        bottom: TabBar(
          controller: _tabController,
          // v15.4.1: الألوان من tabBarTheme الموحد
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'قيد المراجعة'),
            Tab(text: 'السجل المعالج'),
            Tab(text: 'الغرف (شبكات وشركات)'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _PendingJoinsTab(),
          _DecidedJoinsTab(),
          _ProviderRegsTab(),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 1: طلبات قيد المراجعة
// ============================================================
class _PendingJoinsTab extends StatefulWidget {
  const _PendingJoinsTab();

  @override
  State<_PendingJoinsTab> createState() => _PendingJoinsTabState();
}

class _PendingJoinsTabState extends State<_PendingJoinsTab> {
  String _rejectReason = '';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      // v15.4.3: الخادم أولاً ثم الجهاز — طلبات /join/submit من أجهزة أخرى كانت لا تظهر أبداً
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: app.adminFetchJoinRequests(status: 'PENDING'),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ جلب طلبات الانضمام…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل طلبات الانضمام', onRetry: () => app.bump());
          }
          final pending = (snap.data ?? []).map(_JoinRow.fromMap).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(SectionHead.iconForEmoji('🏪'), size: 26, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'طلبات الانضمام التجاري — ${pending.length} بانتظار المراجعة',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'مقدمة عبر شاشة الأنشطة — الاعتماد ينشئ الحساب والمحفظة والمتجر والفرع تلقائياً',
                            style: TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (pending.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                    child: Column(
                      children: [
                        Icon(SectionHead.iconForEmoji('🏪'), size: 40, color: A2Z.primaryOf(context)),
                        const SizedBox(height: 12),
                        const Text('لا طلبات انضمام بانتظار المراجعة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('ستظهر طلبات «انضم بنشاطك» من شاشة الأنشطة هنا فور تقديمها', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                      ],
                    ),
                  ),
                )
              else
                ...pending.map((r) => _buildJoinCard(context, r, app)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildJoinCard(BuildContext context, _JoinRow r, AppState app) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: A2Z.infoSoftOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(SectionHead.iconForEmoji('🏬'), size: 22, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.bizName,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ),
                          if (r.local) ...[
                            const SizedBox(width: 6),
                            const StatusChip('على الجهاز', tone: 'mute', small: true),
                          ],
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(6)),
                            child: Text('قيد المراجعة', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_topCatName(r.topCategory)} • ${r.activityType} • ${r.city}',
                        style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),

            // شبكة تفاصيل الطلب
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
              child: Column(
                children: [
                  _infoRow(context, 'صاحب المنشأة:', r.applicantName, 'رقم الهاتف:', r.phone),
                  const SizedBox(height: 6),
                  _infoRow(context, 'اسم المستخدم المطلوب:', r.username, 'الشارع / العنوان:', r.street.isNotEmpty ? r.street : '—'),
                  if (r.mapCoords != null && r.mapCoords!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text('الإحداثيات الجغرافية: ', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                        Text(r.mapCoords!, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // زر استعراض السجل التجاري
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: A2Z.primaryOf(context),
                side: BorderSide(color: A2Z.primaryOf(context).withValues(alpha: 0.45), style: BorderStyle.solid),
                backgroundColor: A2Z.infoSoftOf(context),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => _showLicensePreview(context, r),
              icon: const Icon(Icons.attachment, size: 16),
       label: const Text(' عرض صورة السجل التجاري والترخيص', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
            ),
            const SizedBox(height: 12),

            // أزرار اتخاذ القرار
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.destructiveOf(context),
                      side: BorderSide(color: A2Z.destructiveOf(context)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _showDecisionDialog(context, r, false),
                    child: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: A2Z.primaryOf(context),
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _showDecisionDialog(context, r, true),
                    child: const Text('اعتماد وإنشاء المتجر ✓', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showLicensePreview(BuildContext context, _JoinRow r) {
    // نعرض مرجع المستند الحقيقي المرفق في الطلب — بلا أرقام سجل أو شارات مختلقة
    final String docRef = r.licenseImageRef?.trim() ?? '';
    final bool hasDoc = docRef.isNotEmpty;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.attach_file_rounded, color: A2Z.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('مستندات الطلب: ${r.bizName}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        content: Container(
          width: double.maxFinite,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: A2Z.softBgOf(ctx),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: A2Z.lineOf(ctx)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(hasDoc ? Icons.link_rounded : Icons.description_outlined, size: 48, color: hasDoc ? A2Z.primary : A2Z.ink3Of(ctx)),
              const SizedBox(height: 12),
              Text(
                hasDoc ? 'مرجع المستند: $docRef' : 'لم يُرفق مستند',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: hasDoc ? 'monospace' : null,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: hasDoc ? A2Z.inkOf(ctx) : A2Z.inkSoftOf(ctx),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'صورة السجل التجاري والترخيص يُرفعها مقدم الطلب وتُراجع مع الطلب — لا تُصدر المنصة شهادة أو اعتماداً هنا.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.5, color: A2Z.ink3Of(ctx)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  void _showDecisionDialog(BuildContext context, _JoinRow r, bool approve) {
    final app = context.read<AppState>();
    _rejectReason = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            title: Text(
              approve ? 'اعتماد «${r.bizName}»؟' : 'رفض طلب «${r.bizName}»؟',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  approve
                      ? 'سيُنشأ حساب صاحب المنشأة موثقاً بالسجل + محفظة شخصية + مركز تجاري + فرع + متجر باسم المنشأة، ويُبلَّغ فوراً.'
                      : 'أدخل سبب الرفض (اختياري) — يُرسل لمقدم الطلب مع إمكانية إعادة التقديم.',
                  style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context)),
                ),
                if (!approve) ...[
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'سبب الرفض',
                      hintText: 'مثال: صورة السجل غير واضحة أو النشاط غير مطابق',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    maxLines: 2,
                    onChanged: (v) => setDlgState(() => _rejectReason = v),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: approve ? A2Z.primaryOf(context) : A2Z.destructiveOf(context),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    // الخادم أولاً (يدعم الطلبات القادمة من أجهزة أخرى) ثم السقوط المحلي
                    final res = await app.adminResolveJoin(
                      requestId: r.id,
                      approve: approve,
                      note: !approve && _rejectReason.isNotEmpty ? _rejectReason : null,
                    );
                    messenger.showSnackBar(SnackBar(
                      content: Text(res.message),
                      backgroundColor: res.ok ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                    ));
                    app.bump();
                  } catch (_) {
                    messenger.showSnackBar(SnackBar(
                      content: const Text('تعذر تنفيذ القرار — تحقق من الاتصال وحاول مجدداً'),
                      backgroundColor: A2Z.destructiveOf(context),
                    ));
                  }
                },
                child: Text(approve ? 'اعتماد نهائي' : 'تأكيد الرفض', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _infoRow(BuildContext context, String l1, String v1, String l2, String v2) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l1, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              Text(v1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l2, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              Text(v2, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
            ],
          ),
        ),
      ],
    );
  }

  String _topCatName(String cat) {
    if (cat == 'SHOPS') return 'محلات ومنتجات';
    if (cat == 'SUPPLIERS') return 'موردين وأعمال';
    if (cat == 'CONSULTING') return 'استشارات قانونية';
    return cat;
  }
}

// ============================================================
// التبويب 2: سجل الطلبات المعالجة
// ============================================================
class _DecidedJoinsTab extends StatelessWidget {
  const _DecidedJoinsTab();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: app.adminFetchJoinRequests(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ جلب السجل…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل سجل الطلبات', onRetry: () => app.bump());
          }
          final all = (snap.data ?? []).map(_JoinRow.fromMap).toList();
          final decided = all.where((r) => r.status != 'PENDING').toList();

          if (decided.isEmpty) {
            return Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text('لا توجد طلبات معالجة سابقة', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: decided.length,
            itemBuilder: (ctx, i) {
              final r = decided[i];
              final isApp = r.status == 'APPROVED';

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isApp ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                    child: Icon(isApp ? Icons.check : Icons.close, color: isApp ? A2Z.okOf(context) : A2Z.destructiveOf(context), size: 18),
                  ),
                  title: Text(r.bizName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                  subtitle: Text(
                    '${r.applicantName} • ${r.phone} • ${r.createdAt.split("T").first}',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isApp ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isApp ? 'معتمد' : 'مرفوض',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isApp ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


// ============================================================
// نموذج عرض موحّد لطلب الانضمام — الـ id نص (uuid من الخادم أو رقم محلي)
// ============================================================
class _JoinRow {
  final String id;
  final String bizName;
  final String topCategory;
  final String activityType;
  final String city;
  final String street;
  final String? mapCoords;
  final String applicantName;
  final String phone;
  final String username;
  final String? licenseImageRef;
  final String status;
  final String? reviewNote;
  final String createdAt;
  final String? resolvedAt;
  final bool local;

  const _JoinRow({
    required this.id,
    required this.bizName,
    required this.topCategory,
    required this.activityType,
    required this.city,
    required this.street,
    this.mapCoords,
    required this.applicantName,
    required this.phone,
    required this.username,
    this.licenseImageRef,
    required this.status,
    this.reviewNote,
    required this.createdAt,
    this.resolvedAt,
    this.local = false,
  });

  factory _JoinRow.fromMap(Map<String, dynamic> m) {
    String s(String key) => m[key]?.toString() ?? '';
    String? n(String key) {
      final v = m[key]?.toString();
      return (v == null || v.isEmpty) ? null : v;
    }

    return _JoinRow(
      id: s('id'),
      bizName: s('bizName'),
      topCategory: s('topCategory'),
      activityType: s('activityType'),
      city: s('city'),
      street: s('street'),
      mapCoords: n('mapCoords'),
      applicantName: s('applicantName'),
      phone: s('phone'),
      username: s('username'),
      licenseImageRef: n('licenseImageRef'),
      status: m['status']?.toString() ?? 'PENDING',
      reviewNote: n('reviewNote'),
      createdAt: s('createdAt'),
      resolvedAt: n('resolvedAt'),
      local: m['local'] == true,
    );
  }
}

// ============================================================
// التبويب 3: الغرف — تسجيلات مزودي الخدمة الذاتية (REQ العميل 29/11)
// شبكات الواي فاي + شركات التوصيل: قائمة قيد المراجعة + الاعتماد/الرفض
// الخادم أولاً (admin/registry-list عبر POST) ثم السقوط المحلي
// ============================================================
class _ProviderRegsTab extends StatefulWidget {
  const _ProviderRegsTab();

  @override
  State<_ProviderRegsTab> createState() => _ProviderRegsTabState();
}

class _ProviderRegsTabState extends State<_ProviderRegsTab> {
  bool _busy = false;
  List<ProviderReg> _regs = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    // الخادم أولاً — عبر POST (المسار لا يقبل GET فكان يفشل دائماً بـ 404)
    try {
      final remote = await app.adminFetchRegistry();
      if (remote.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _regs = remote.map((j) => ProviderReg.fromApi(j)).toList();
          _loaded = true;
        });
        return;
      }
    } catch (_) {}
    // السقوط المحلي
    final local = await app.repo.allProviderRegs();
    if (!mounted) return;
    setState(() {
      _regs = local;
      _loaded = true;
    });
  }

  Future<void> _resolve(ProviderReg r, bool approve) async {
    final app = context.read<AppState>();
    String? note;
    if (!approve) {
      note = await _askRejectNote();
      if (note == null) return;
    } else {
      final confirmed = await _confirm(title: 'اعتماد ${r.kindLabel}', body: 'اعتماد «${r.companyName}» (${r.city})؟ سيرسل إشعاراً فورياً لصاحبه.');
      if (confirmed != true) return;
    }
    setState(() => _busy = true);
    String msg;
    bool ok = false;
    try {
      final res = await ApiClient.instance.post('/admin/${approve ? 'registry-approve' : 'registry-reject'}',
          data: {'registrationId': r.id, if (note != null && note.isNotEmpty) 'note': note});
      if (res['ok'] == true) {
        ok = true;
        msg = approve ? 'تم اعتماد التسجيل — وصل إشعار صاحبه' : 'تم رفض الطلب';
        await app.repo.resolveProviderReg(regId: r.id, approve: approve, adminId: app.me?.id ?? 0, note: note);
      } else {
        // الخادم يرجع سبب الرفض في الحقل error (وليس message)
        msg = '${res['error'] ?? res['message'] ?? 'تعذر تنفيذ الإجراء'}';
      }
    } catch (_) {
      final local = await app.repo.resolveProviderReg(regId: r.id, approve: approve, adminId: app.me?.id ?? 0, note: note);
      ok = local.ok;
      msg = local.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: ok ? A2Z.okOf(context) : A2Z.destructiveOf(context)));
    await _load();
    app.bump();
  }

  Future<bool?> _confirm({required String title, required String body}) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
        content: Text(body, style: const TextStyle(fontSize: 13, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
  }

  Future<String?> _askRejectNote() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سبب الرفض', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          maxLength: 300,
          decoration: const InputDecoration(hintText: 'اكتب سبب الرفض — يصل لصاحب الطلب', counterText: ''),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim().isEmpty ? 'بيانات غير مكتملة' : ctrl.text.trim()),
            child: const Text('رفض الطلب'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const LoadingView(label: 'جارٍ جلب تسجيلات الغرف…');
    final pending = _regs.where((r) => r.status == 'PENDING').toList();
    final decided = _regs.where((r) => r.status != 'PENDING').toList();

    if (_regs.isEmpty) {
      return EmptyState(
        icon: '🚚',
        title: 'لا توجد تسجيلات غرف بعد',
        sub: 'طلبات شبكات الواي فاي وشركات التوصيل تظهر هنا فور تقديمها من شاشة الأنشطة',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // لافتة
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [A2Z.primaryOf(context).withValues(alpha: 0.10), A2Z.infoOf(context).withValues(alpha: 0.08)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.30)),
            ),
            child: Row(
              children: [
                Icon(Icons.hub_rounded, color: A2Z.primaryOf(context), size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'الغرف المقدمة ذاتياً: ${_regs.length} — قيد المراجعة: ${pending.length}\nاعتماد الشبكة/الغرفة يرسل إشعاراً فورياً لصاحبها',
                    style: const TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (pending.isNotEmpty) ...[
            SectionHead(icon: '⏳', title: 'قيد المراجعة', sub: '${pending.length} طلب بانتظار قرارك'),
            ...pending.map((r) => _regCard(r, decided: false)),
          ],
          if (decided.isNotEmpty) ...[
            const SizedBox(height: 10),
      SectionHead(icon: '', title: 'المعالجة', sub: '${decided.length} تسجيل مُعتمد أو مرفوض'),
            ...decided.map((r) => _regCard(r, decided: true)),
          ],
        ],
      ),
    );
  }

  Widget _regCard(ProviderReg r, {required bool decided}) {
    final okColor = A2Z.okOf(context);
    final errColor = A2Z.destructiveOf(context);
    final warnColor = A2Z.warnOf(context);
    final (color, label, icon) = switch (r.status) {
      'APPROVED' => (okColor, 'معتمد', Icons.check_circle_rounded),
      'REJECTED' => (errColor, 'مرفوض', Icons.cancel_rounded),
      _ => (warnColor, 'قيد المراجعة', Icons.hourglass_top_rounded),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: (r.isWifi ? A2Z.infoOf(context) : A2Z.primaryOf(context)).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(r.isWifi ? Icons.wifi_rounded : Icons.local_shipping_rounded,
                    color: r.isWifi ? A2Z.infoOf(context) : A2Z.primaryOf(context), size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.companyName, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                    Text('${r.kindLabel} — ${r.contactName}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13, color: color),
                    const SizedBox(width: 4),
                    Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _chip(Icons.phone_rounded, r.phone),
              _chip(Icons.location_city_rounded, '${r.city}${r.area != null && r.area!.isNotEmpty ? ' — ${r.area}' : ''}'),
              _chip(Icons.schedule_rounded, r.createdAt.length > 16 ? r.createdAt.substring(0, 16).replaceFirst('T', ' ') : r.createdAt),
            ],
          ),
          if (r.details != null && r.details!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(r.details!, style: TextStyle(fontSize: 11.5, height: 1.5, color: A2Z.inkSoftOf(context))),
          ],
          if (r.reviewNote != null && r.reviewNote!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('ملاحظة: ${r.reviewNote}', style: TextStyle(fontSize: 11, height: 1.4, color: A2Z.ink3Of(context))),
          ],
          if (!decided) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: A2Z.okOf(context),
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: _busy ? null : () => _resolve(r, true),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('اعتماد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.destructiveOf(context),
                      side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: _busy ? null : () => _resolve(r, false),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: A2Z.ink3Of(context)),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
        ],
      ),
    );
  }
}
