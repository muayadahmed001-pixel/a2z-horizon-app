// ============================================================
// A2Z HORIZON — شاشة التدقيق الأمني وقاطع الدائرة التشغيلي
// مطابقة دقيقة 1:1 لـ HaltsAdmin & AuditAdmin في Next.js (admin-portal.tsx)
// قاطع الدائرة للأمان المالي + سجل تدقيق الحركات غير القابل للتلاعب (SHA-256)
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

/// سجل التوقفات من الخادم مباشرة: GET /admin/halts (حتى 50 حالة)
Future<List<Map<String, Object?>>> _fetchServerHalts() async {
  final res = await AdminGovApi.instance.halts();
  final halts = serverRows(res['halts']);
  return halts.map((h) => <String, Object?>{
        'id': serverText(h, 'id'),
        'checkName': serverText(h, 'checkName').isEmpty ? 'فحص رقابي' : serverText(h, 'checkName'),
        'details': serverText(h, 'details'),
        'isResolved': serverBool(h['isResolved']) ? 1 : 0,
        'resolvedBy': h['resolvedBy']?.toString(),
        'resolvedAt': h['resolvedAt'] == null ? null : serverDate(h['resolvedAt']),
        'createdAt': serverDate(h['createdAt']),
      }).toList();
}

/// سجل التدقيق من الخادم مباشرة: GET /admin/audit (آخر 100)
Future<List<AuditLog>> _fetchServerAuditLogs() async {
  final res = await AdminGovApi.instance.audit();
  final logs = serverRows(res['logs']);
  return logs.asMap().entries.map((e) {
    final user = serverMap(e.value['user']);
    var details = serverText(e.value, 'details');
    final entity = serverText(e.value, 'entity');
    final entityId = serverText(e.value, 'entityId');
    if (details.isEmpty) details = entity.isEmpty ? 'حدث إداري' : '$entity${entityId.isEmpty ? '' : ' • $entityId'}';
    final performer = user == null ? '' : ' — المنفذ: ${serverText(user, 'fullName')}';
    return AuditLog(
      id: e.key + 1,
      actorId: null,
      action: serverText(e.value, 'action'),
      details: details + performer,
      createdAt: serverDate(e.value['createdAt']),
    );
  }).toList();
}

class AdminAuditHaltsView extends StatefulWidget {
  final VoidCallback? onBack;

  const AdminAuditHaltsView({super.key, this.onBack});

  @override
  State<AdminAuditHaltsView> createState() => _AdminAuditHaltsViewState();
}

class _AdminAuditHaltsViewState extends State<AdminAuditHaltsView> with SingleTickerProviderStateMixin {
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
    // v16.4.7 إصلاح تباين: كانت تسميات التبويبات بيضاء (white/white70) على
    // خلفية فاتحة — «سجل التدقيق الأمني» كانت شبه مخفية تماماً. صارت بألوان
    // الثيم المتكيفة: زرقاء ملكية للنشط ورمادية واضحة لغير النشط (فاتح/ليلي)
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'التدقيق الأمني وقاطع الدائرة',
          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17),
        ),
        leading: widget.onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
              )
            : null,
        bottom: TabBar(
          controller: _tabController,
          labelColor: cs.primary,
          unselectedLabelColor: A2Z.ink3Of(context),
          indicatorColor: cs.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
          tabs: const [
            Tab(text: 'قاطع الدائرة والتوقفات'),
            Tab(text: 'سجل التدقيق الأمني'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _CircuitBreakerHaltsTab(),
          _AuditLogsStreamTab(),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 1: قاطع الدائرة وحالات التوقف التشغيلي (HaltsAdmin)
// ============================================================
class _CircuitBreakerHaltsTab extends StatefulWidget {
  const _CircuitBreakerHaltsTab();

  @override
  State<_CircuitBreakerHaltsTab> createState() => _CircuitBreakerHaltsTabState();
}

class _CircuitBreakerHaltsTabState extends State<_CircuitBreakerHaltsTab> {
  bool _runningHeartbeat = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, Object?>>>(
        future: _fetchServerHalts(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const LoadingView(label: 'جارٍ جلب حالات التوقف…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر جلب حالات التوقف', onRetry: () => app.bump());
          }
          final halts = snap.data ?? [];
          final activeHalts = halts.where((h) => (h['isResolved'] as int? ?? 0) == 0).toList();
          final isNormal = activeHalts.isEmpty;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // حالة قاطع الدائرة الكبرى
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isNormal ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isNormal ? A2Z.okOf(context).withValues(alpha: 0.35) : A2Z.destructiveOf(context).withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: isNormal ? A2Z.okOf(context).withValues(alpha: 0.18) : A2Z.destructiveOf(context).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isNormal ? Icons.verified_user_rounded : Icons.gpp_bad_rounded,
                        color: isNormal ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isNormal ? 'قاطع الدائرة: نشط والنظام آمن' : 'تنبيه: قاطع الدائرة مفعل!',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: isNormal ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isNormal
                                ? 'لا توجد توقفات نشطة — العمليات تعمل بشكل طبيعي.'
                                : 'تم رصد تباين محاسبي أو أمر مشبوه وتوقفت العمليات المتأثرة لحماية الأصول.',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 11,
                              color: isNormal ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // زر فحص سلامة الميزان المزدوج اللحظي (Instant Heartbeat Test)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  side: BorderSide(color: cs.primary, width: 1.4),
                  foregroundColor: cs.primary,
                  backgroundColor: cs.primary.withValues(alpha: 0.08),
                ),
                onPressed: _runningHeartbeat ? null : _runHeartbeatCheck,
                icon: _runningHeartbeat
                    ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
                    : Icon(Icons.speed_rounded, color: cs.primary, size: 20),
                // v16.4.7 إصلاح عرض: النص كان سطراً واحداً طويلاً يلتف عبر اتجاه
                // النص مسبباً تشوه الأقواس («(Double-Entry» ثم «(Heartbeat)» على
                // سطرين منفصلين بأقواس معكوسة) — فصلناه لسطرين متعمدين
                label: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'فحص نبض الميزان المزدوج اللحظي',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: cs.primary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '(Double-Entry Heartbeat)',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 10.5, color: cs.primary.withValues(alpha: 0.75)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // عنوان قائمة حالات التوقف
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'سجل قاطع الدائرة والتوقفات',
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  Text(
                    '${halts.length} حالة مسجلة',
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (halts.isEmpty)
                _buildEmptyHalts()
              else
                ...halts.map((h) => _buildHaltCard(h)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEmptyHalts() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 48, color: A2Z.okOf(context)),
          const SizedBox(height: 12),
          Text(
            'لا توجد أي حالات توقف مسجلة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkOf(context)),
          ),
          const SizedBox(height: 4),
          Text(
            'لم يُفعّل قاطع الدائرة المحاسبي حتى الآن — يمكنك التحقق من ميزان المراجعة بزر «فحص نبض الميزان المزدوج».',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildHaltCard(Map<String, Object?> h) {
    final isResolved = (h['isResolved'] as int? ?? 0) == 1;
    final id = h['id']?.toString() ?? '';
    final cs = Theme.of(context).colorScheme;
    final checkName = (h['checkName'] ?? '').toString().isNotEmpty ? h['checkName'] as String : 'فحص رقابي';
    final details = (h['details'] ?? '') as String;
    final createdAt = (h['createdAt'] ?? '') as String;
    final resolvedBy = h['resolvedBy'] as String?;
    final resolvedAt = h['resolvedAt'] as String?;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isResolved ? cs.outline.withValues(alpha: 0.5) : A2Z.destructiveOf(context).withValues(alpha: 0.5),
          width: isResolved ? 1 : 1.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      isResolved ? Icons.check_circle_rounded : Icons.report_problem_rounded,
                      color: isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        checkName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isResolved ? 'تمت المعالجة' : 'توقف نشط',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                    color: isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            details,
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.4),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'التاريخ: ${createdAt.length >= 16 ? createdAt.substring(0, 16) : createdAt}',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
              ),
              if (isResolved && resolvedBy != null)
                Text(
                  'المعالج: $resolvedBy ${resolvedAt != null && resolvedAt.length >= 10 ? "(${resolvedAt.substring(0, 10)})" : ""}',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.okOf(context), fontWeight: FontWeight.w700),
                ),
            ],
          ),
          if (!isResolved) ...[
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.primaryOf(context),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => _confirmResolveHalt(id),
              child: const Text('معالجة التوقف واستئناف العمليات', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  void _runHeartbeatCheck() async {
    // فحص حقيقي من الدفتر: القاعدة الذهبية (مدين = دائن لكل عملة) + ميزان المراجعة
    // — بدل نتيجة «مطابق 100%» الثابتة التي لم تُحسب من أي بيانات
    setState(() => _runningHeartbeat = true);
    final app = context.read<AppState>();
    Map<String, Object?> golden;
    List<Map<String, Object?>> tb;
    try {
      golden = await app.repo.goldenRule();
      tb = await app.repo.trialBalance();
    } catch (_) {
      if (!mounted) return;
      setState(() => _runningHeartbeat = false);
      toast(context, 'تعذر إجراء الفحص الآن — حاول مجدداً', error: true);
      return;
    }
    if (!mounted) return;
    setState(() => _runningHeartbeat = false);

    final bool balanced = golden['balanced'] == true;
    final currencies = ((golden['currencies'] as List?) ?? []).cast<Map<String, Object?>>();
    final int totalLines = currencies.fold<int>(0, (sum, r) => sum + ((r['lines'] as int? ?? 0)));
    final Color okColor = A2Z.okOf(context);
    final Color badColor = A2Z.destructiveOf(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(balanced ? Icons.verified : Icons.warning_amber_rounded, color: balanced ? okColor : badColor, size: 24),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('فحص نبض الميزان المزدوج', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'نتائج القاعدة الذهبية (المدين = الدائن لكل عملة) محسوبة الآن من الدفتر:',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            if (currencies.isEmpty)
              Text('لا توجد قيود مسجلة بعد — لا يوجد ما يُطابق', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.ink3Of(ctx)))
            else
              for (final r in currencies) _goldenRow(r, okColor, badColor),
            const SizedBox(height: 8),
            Text(
              'عدد الحسابات في ميزان المراجعة: ${tb.length} • إجمالي القيود المفحوصة: $totalLines',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(ctx)),
            ),
            const SizedBox(height: 6),
            Text(
              'ملاحظة: تغطية البنوك وخزائن المعادن تُفحص في بطاقة «الامتثال المالي» بقسم النزاعات وAML.',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, height: 1.4, color: A2Z.ink3Of(ctx)),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
            child: const Text('إغلاق', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  /// سطر عملة واحد من القاعدة الذهبية: مدين/دائن/الفرق بالأرقام الحقيقية
  Widget _goldenRow(Map<String, Object?> r, Color okColor, Color badColor) {
    const Map<String, String> syms = {'YER': 'ر.ي', 'SAR': 'ر.س', 'USD': '\$', 'AED': 'د.إ', 'EGP': 'ج.م'};
    final String cur = '${r['currency']}';
    final int debits = (r['debits'] as int? ?? 0);
    final int credits = (r['credits'] as int? ?? 0);
    final int diff = (debits - credits).abs();
    final bool ok = diff == 0;
    final String sym = syms[cur] ?? cur;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        ok
            ? '• $cur: مدين ${Money.fmt(debits)} = دائن ${Money.fmt(credits)} $sym (مطابق ✓)'
            : '• $cur: مدين ${Money.fmt(debits)} — دائن ${Money.fmt(credits)} — الفرق ${Money.fmt(diff)} $sym (غير مطابق ✗)',
        style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: ok ? okColor : badColor),
      ),
    );
  }

  void _confirmResolveHalt(String haltId) {
    final noteCtrl = TextEditingController(text: 'تمت المراجعة والتأكد من سلامة القيود واستئناف الخدمة');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('معالجة التوقف واستئناف العمليات', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سيتم وضع علامة "تمت المعالجة" واستئناف الخدمة فوراً. اكتب ملاحظة الإغلاق الرقابي:',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.inkSoftOf(context)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                // QA: حقل بلا تسمية — أُضيفت تسمية واضحة
                labelText: 'ملاحظة الإغلاق الرقابي',
                alignLabelWithHint: true,
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
            onPressed: () async {
              // الخادم يقيّد رفع التوقف عمداً (409) دون إثبات بنكي خارجي
              // وموافقة مستقلة موثقة — رسالته تُعرض للمدير بصراحة.
              try {
                await AdminGovApi.instance.resolveHalt(haltId: haltId, reason: noteCtrl.text.trim());
                if (!mounted) return;
                Navigator.pop(ctx);
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تمت معالجة التوقف على الخادم'), backgroundColor: A2Z.ok),
                );
              } catch (err) {
                if (!mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err.toString()), backgroundColor: A2Z.destructiveOf(context)),
                );
              }
            },
            child: const Text('تأكيد الاستئناف', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 2: سجل التدقيق الأمني والعمليات (AuditAdmin)
// ============================================================
class _AuditLogsStreamTab extends StatefulWidget {
  const _AuditLogsStreamTab();

  @override
  State<_AuditLogsStreamTab> createState() => _AuditLogsStreamTabState();
}

class _AuditLogsStreamTabState extends State<_AuditLogsStreamTab> {
  String _filter = 'ALL'; // ALL, AUTH, MONEY, ADMIN

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<AuditLog>>(
        future: _fetchServerAuditLogs(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const LoadingView(label: 'جارٍ جلب سجل التدقيق…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر جلب سجل التدقيق', onRetry: () => app.bump());
          }
          final allLogs = snap.data ?? [];
          final filteredLogs = allLogs.where((l) {
            if (_filter == 'AUTH') return l.action.contains('LOGIN') || l.action.contains('AUTH') || l.action.contains('OTP');
            if (_filter == 'MONEY') return l.action.contains('TRANSFER') || l.action.contains('DEPOSIT') || l.action.contains('EXCHANGE');
            if (_filter == 'ADMIN') return l.action.contains('ROLE') || l.action.contains('HALT') || l.action.contains('SETTLE');
            return true;
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة الأمان المشفرة (SHA-256 Tamper-evident Assurance)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0A1F44), Color(0xFF0D47A1)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.security_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'سجل تدقيق مشفّر تسلسلياً (Hash-Chained)',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'كل حركة تسجل برقم متسلسل، ولا يمكن تعديل أو حذف أي حركة بأثر رجعي.',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 10.5,
                              color: const Color(0xFFBBDEFB),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // تصفية السجل — v16.45 QA: شرائح أفقية → قائمة منسدلة واحدة
              // مع الحفاظ على العدّاد الحي وقيمة الفلتر نفسها
              DropdownButtonFormField<String>(
                key: ValueKey('audit-filter-$_filter'),
                initialValue: _filter,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'فلتر سجل التدقيق',
                  prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'ALL',
                    child: Row(children: [
                      const Icon(Icons.list_alt_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('الكل (${allLogs.length})')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'AUTH',
                    child: Row(children: [
                      const Icon(Icons.security_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('الأمان والدخول')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'MONEY',
                    child: Row(children: [
                      const Icon(Icons.paid_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('حركات الأموال')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'ADMIN',
                    child: Row(children: [
                      const Icon(Icons.admin_panel_settings_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('الإدارة والرقابة')),
                    ]),
                  ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _filter = v);
                },
              ),
              const SizedBox(height: 14),

              // قائمة حركات التدقيق
              if (filteredLogs.isEmpty)
                _buildEmptyLogs()
              else
                ...filteredLogs.map((l) => _buildAuditRowCard(l)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAuditRowCard(AuditLog l) {
    final isAuth = l.action.contains('LOGIN') || l.action.contains('AUTH') || l.action.contains('OTP');
    final isMoney = l.action.contains('TRANSFER') || l.action.contains('DEPOSIT') || l.action.contains('EXCHANGE');

    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color badgeColor;
    if (isAuth) {
      badgeColor = cs.primary;
    } else if (isMoney) {
      badgeColor = A2Z.okOf(context);
    } else {
      badgeColor = A2Z.primaryOf(context);
    }
    final badgeBg = badgeColor.withValues(alpha: isDark ? 0.20 : 0.12);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  _actionLabel(l.action),
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 10.5,
                    color: badgeColor,
                  ),
                ),
              ),
              Text(
                'سجل #${l.id} • ${l.createdAt.length >= 16 ? l.createdAt.substring(0, 16) : l.createdAt}',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l.details,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: A2Z.inkOf(context),
              height: 1.35,
            ),
          ),
          if (l.actorId != null) ...[
            const SizedBox(height: 4),
            Text(
              'المنفذ: مستخدم #${l.actorId}',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
            ),
          ],
        ],
      ),
    );
  }

  String _actionLabel(String action) {
    switch (action) {
      case 'AUTH_LOGIN':
        return 'تسجيل دخول';
      case 'AUTH_REGISTER':
        return 'إنشاء حساب جديد';
      case 'AUTH_OTP':
        return 'تحقق رمز OTP';
      case 'MONEY_TRANSFER':
        return 'تحويل نقدي فوري';
      case 'MONEY_DEPOSIT':
        return 'إيداع نقدي';
      case 'MONEY_WITHDRAW':
        return 'سحب نقدي';
      case 'FX_EXCHANGE':
        return 'مصارفة عملات';
      case 'GOLD_BUY':
        return 'شراء ذهب';
      case 'GOLD_SELL':
        return 'بيع ذهب';
      case 'HALT_RESOLVED':
        return 'استئناف قاطع الدائرة';
      default:
        // كود غير معروف بصيغة تقنية (ALL_CAPS) — نص عام بدل الرمز الخام
        if (RegExp(r'^[A-Z0-9_]+$').hasMatch(action)) return 'حركة إدارية';
        return action;
    }
  }

  Widget _buildEmptyLogs() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Icon(Icons.history_toggle_off_rounded, size: 48, color: A2Z.ink3Of(context)),
          const SizedBox(height: 10),
          Text(
            'لا توجد سجلات تدقيق مسجلة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkOf(context)),
          ),
        ],
      ),
    );
  }
}
