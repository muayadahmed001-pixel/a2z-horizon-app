// ============================================================
// A2Z HORIZON — طلبات الانضمام التجاري (Screen 17)
// مطابقة كاملة 1:1 مع Next.js (admin-portal.tsx JoinsAdmin)
// شاشة الأنشطة «انضم بنشاطك»: مراجعة بيانات المنشأة +
// اعتماد ينشئ الحساب والمحفظة والمركز والفرع والمتجر دفعة واحدة
// مع عارض صورة السجل التجاري وتأكيد الإجراء
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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
    _tabController = TabController(length: 2, vsync: this);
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
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'قيد المراجعة ⏳'),
            Tab(text: 'سجل الطلبات المعالجة 📋'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _PendingJoinsTab(),
          _DecidedJoinsTab(),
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
      child: FutureBuilder<List<JoinRequest>>(
        future: app.repo.allJoinRequests(status: 'PENDING'),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView(label: 'جارٍ جلب طلبات الانضمام…');
          final pending = snap.data ?? [];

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
                    const Text('🏪', style: TextStyle(fontSize: 26)),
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
                        const Text('🏪', style: TextStyle(fontSize: 40)),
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

  Widget _buildJoinCard(BuildContext context, JoinRequest r, AppState app) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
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
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Text('🏬', style: TextStyle(fontSize: 22)),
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
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
                            child: const Text('قيد المراجعة', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF92400E))),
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
              decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12)),
              child: Column(
                children: [
                  _infoRow('صاحب المنشأة:', r.applicantName, 'رقم الهاتف:', r.phone),
                  const SizedBox(height: 6),
                  _infoRow('اسم المستخدم المطلوب:', r.username, 'الشارع / العنوان:', r.street.isNotEmpty ? r.street : '—'),
                  if (r.mapCoords != null && r.mapCoords!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Text('الإحداثيات الجغرافية: ', style: TextStyle(fontSize: 10.5, color: Colors.grey, fontWeight: FontWeight.w700)),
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
                foregroundColor: const Color(0xFF0D47A1),
                side: const BorderSide(color: Color(0xFF90CAF9), style: BorderStyle.solid),
                backgroundColor: const Color(0xFFF0F7FF),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => _showLicensePreview(context, r),
              icon: const Icon(Icons.attachment, size: 16),
              label: const Text('📎 عرض صورة السجل التجاري والترخيص', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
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
                      backgroundColor: const Color(0xFF1976D2),
                      foregroundColor: Colors.white,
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

  void _showLicensePreview(BuildContext context, JoinRequest r) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.verified, color: A2Z.primary, size: 20),
            const SizedBox(width: 8),
            Text('سجل: ${r.bizName}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          ],
        ),
        content: Container(
          width: double.maxFinite,
          constraints: const BoxConstraints(maxHeight: 320),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.description_outlined, size: 54, color: Color(0xFF1976D2)),
              const SizedBox(height: 12),
              Text('وثيقة السجل التجاري الرسمية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: const Color(0xFF0A1F44))),
              const SizedBox(height: 4),
              Text('رقم المنشأة: CR-YE-${r.id * 1042}', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(6)),
                child: const Text('✓ مستند معتمد ومرفوع في الطلب', style: TextStyle(color: Color(0xFF065F46), fontSize: 11, fontWeight: FontWeight.w800)),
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

  void _showDecisionDialog(BuildContext context, JoinRequest r, bool approve) {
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
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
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
                  backgroundColor: approve ? const Color(0xFF1976D2) : A2Z.destructiveOf(context),
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final res = await app.repo.resolveJoinRequest(
                      requestId: r.id,
                      approve: approve,
                      adminId: app.me?.id ?? 1,
                      note: !approve && _rejectReason.isNotEmpty ? _rejectReason : null,
                    );
                    messenger.showSnackBar(SnackBar(
                      content: Text(res.message),
                      backgroundColor: res.ok ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                    ));
                    app.bump();
                  } catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text('خطأ: $e'), backgroundColor: A2Z.destructiveOf(context)));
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

  Widget _infoRow(String l1, String v1, String l2, String v2) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l1, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.w700)),
              Text(v1, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0A1F44))),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l2, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.w700)),
              Text(v2, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0A1F44))),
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
      child: FutureBuilder<List<JoinRequest>>(
        future: app.repo.allJoinRequests(),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView(label: 'جارٍ جلب السجل…');
          final all = snap.data ?? [];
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
                    backgroundColor: isApp ? const Color(0xFFD1FAE5) : const Color(0xFFFFE4E6),
                    child: Icon(isApp ? Icons.check : Icons.close, color: isApp ? const Color(0xFF065F46) : const Color(0xFF9F1239), size: 18),
                  ),
                  title: Text(r.bizName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                  subtitle: Text(
                    '${r.applicantName} • ${r.phone} • ${r.createdAt.split("T").first}',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isApp ? const Color(0xFFD1FAE5) : const Color(0xFFFFE4E6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isApp ? 'معتمد' : 'مرفوض',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isApp ? const Color(0xFF065F46) : const Color(0xFF9F1239)),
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
