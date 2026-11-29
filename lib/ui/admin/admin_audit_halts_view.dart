// ============================================================
// A2Z HORIZON — شاشة التدقيق الأمني وقاطع الدائرة التشغيلي
// مطابقة دقيقة 1:1 لـ HaltsAdmin & AuditAdmin في Next.js (admin-portal.tsx)
// قاطع الدائرة للأمان المالي + سجل تدقيق الحركات غير القابل للتلاعب (SHA-256)
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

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
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
          tabs: const [
            Tab(text: 'قاطع الدائرة والتوقفات ⚡'),
            Tab(text: 'سجل التدقيق الأمني 🛡️'),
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

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, Object?>>>(
        future: app.repo.systemHalts(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
                  color: isNormal ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isNormal ? const Color(0xFFBBF7D0) : const Color(0xFFFECACA),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: isNormal ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isNormal ? Icons.verified_user_rounded : Icons.gpp_bad_rounded,
                        color: isNormal ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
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
                              color: isNormal ? const Color(0xFF15803D) : const Color(0xFF991B1B),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isNormal
                                ? 'ميزان المراجعة متطابق بالكامل مع كشوفات البنوك — لا توجد انحرافات محاسبية.'
                                : 'تم رصد تباين محاسبي أو أمر مشبوه وتوقفت العمليات المتأثرة لحماية الأصول.',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 11,
                              color: isNormal ? const Color(0xFF166534) : const Color(0xFFB91C1C),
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
                  side: const BorderSide(color: Color(0xFF1976D2), width: 1.4),
                  backgroundColor: const Color(0xFFE3F2FD).withValues(alpha: 0.3),
                ),
                onPressed: _runningHeartbeat ? null : _runHeartbeatCheck,
                icon: _runningHeartbeat
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.speed_rounded, color: Color(0xFF0D47A1), size: 20),
                label: const Text(
                  'فحص نبض الميزان المزدوج اللحظي (Double-Entry Heartbeat)',
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF0D47A1)),
                ),
              ),
              const SizedBox(height: 18),

              // عنوان قائمة حالات التوقف
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'سجل قاطع الدائرة والتوقفات',
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: Color(0xFF0A1F44)),
                  ),
                  Text(
                    '${halts.length} حالة مسجلة',
                    style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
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
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: const [
          Icon(Icons.check_circle_outline_rounded, size: 48, color: Color(0xFF16A34A)),
          SizedBox(height: 12),
          Text(
            'لا توجد أي حالات توقف — النظام يعمل بسلاسة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF0A1F44)),
          ),
          SizedBox(height: 4),
          Text(
            'قاطع الدائرة المحاسبي لم يُفعّل ولا مرة، وأرصدة الأمانة والبنوك مطابقة في كل ثانية.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildHaltCard(Map<String, Object?> h) {
    final isResolved = (h['isResolved'] as int? ?? 0) == 1;
    final id = h['id'] as int;
    final checkName = (h['checkName'] ?? 'CIRCUIT_BREAKER') as String;
    final details = (h['details'] ?? '') as String;
    final createdAt = (h['createdAt'] ?? '') as String;
    final resolvedBy = h['resolvedBy'] as String?;
    final resolvedAt = h['resolvedAt'] as String?;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isResolved ? const Color(0xFFE2E8F0) : const Color(0xFFFECACA),
          width: isResolved ? 1 : 1.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isResolved ? Icons.check_circle_rounded : Icons.report_problem_rounded,
                    color: isResolved ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    checkName,
                    style: const TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      color: Color(0xFF0A1F44),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isResolved ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isResolved ? 'تمت المعالجة ✓' : 'توقف نشط ⚠️',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                    color: isResolved ? const Color(0xFF15803D) : const Color(0xFFDC2626),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            details,
            style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: Color(0xFF334155), height: 1.4),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'التاريخ: ${createdAt.length >= 16 ? createdAt.substring(0, 16) : createdAt}',
                style: const TextStyle(fontFamily: 'A2Z', fontSize: 10, color: Color(0xFF94A3B8)),
              ),
              if (isResolved && resolvedBy != null)
                Text(
                  'المعالج: $resolvedBy ${resolvedAt != null && resolvedAt.length >= 10 ? "(${resolvedAt.substring(0, 10)})" : ""}',
                  style: const TextStyle(fontFamily: 'A2Z', fontSize: 10, color: Color(0xFF16A34A), fontWeight: FontWeight.w700),
                ),
            ],
          ),
          if (!isResolved) ...[
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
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
              'ملاحظة: تغطية البنوك (1101 = 2101 + 2105) وخزائن المعادن تُفحص في بطاقة «الامتثال» بتبويب أدوات الإدارة.',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, height: 1.4, color: A2Z.ink3Of(ctx)),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1)),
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

  void _confirmResolveHalt(int haltId) {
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
            const Text(
              'سيتم وضع علامة "تمت المعالجة" واستئناف الخدمة فوراً. اكتب ملاحظة الإغلاق الرقابي:',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1)),
            onPressed: () async {
              final app = context.read<AppState>();
              await app.repo.resolveHalt(haltId, noteCtrl.text.trim(), app.me?.id ?? 1);
              if (!mounted) return;
              Navigator.pop(ctx);
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تمت معالجة التوقف بنجاح ✓'), backgroundColor: Color(0xFF16A34A)),
              );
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
        future: app.repo.auditLogs(limit: 80),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
                        children: const [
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
                              color: Color(0xFFBBDEFB),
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

              // أزرار تصفية السجل
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip('ALL', 'الكل (${allLogs.length})'),
                    const SizedBox(width: 6),
                    _buildFilterChip('AUTH', 'الأمان والدخول'),
                    const SizedBox(width: 6),
                    _buildFilterChip('MONEY', 'حركات الأموال'),
                    const SizedBox(width: 6),
                    _buildFilterChip('ADMIN', 'الإدارة والرقابة'),
                  ],
                ),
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

  Widget _buildFilterChip(String key, String label) {
    final sel = _filter == key;
    return ChoiceChip(
      selected: sel,
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'A2Z',
          fontWeight: sel ? FontWeight.w900 : FontWeight.w700,
          fontSize: 11.5,
          color: sel ? Colors.white : const Color(0xFF475569),
        ),
      ),
      selectedColor: const Color(0xFF0D47A1),
      backgroundColor: Colors.white,
      side: BorderSide(color: sel ? const Color(0xFF0D47A1) : const Color(0xFFE2E8F0)),
      onSelected: (_) => setState(() => _filter = key),
    );
  }

  Widget _buildAuditRowCard(AuditLog l) {
    final isAuth = l.action.contains('LOGIN') || l.action.contains('AUTH') || l.action.contains('OTP');
    final isMoney = l.action.contains('TRANSFER') || l.action.contains('DEPOSIT') || l.action.contains('EXCHANGE');

    Color badgeColor;
    Color badgeBg;
    if (isAuth) {
      badgeColor = const Color(0xFF2563EB);
      badgeBg = const Color(0xFFEFF6FF);
    } else if (isMoney) {
      badgeColor = const Color(0xFF16A34A);
      badgeBg = const Color(0xFFDCFCE7);
    } else {
      badgeColor = const Color(0xFF7C3AED);
      badgeBg = const Color(0xFFF5F3FF);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                style: const TextStyle(fontFamily: 'A2Z', fontSize: 10, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l.details,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
              height: 1.35,
            ),
          ),
          if (l.actorId != null) ...[
            const SizedBox(height: 4),
            Text(
              'المستخدم المستهدف / المنفذ: ID #${l.actorId}',
              style: const TextStyle(fontFamily: 'A2Z', fontSize: 10, color: Color(0xFF64748B)),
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
        return action;
    }
  }

  Widget _buildEmptyLogs() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: const [
          Icon(Icons.history_toggle_off_rounded, size: 48, color: Color(0xFF94A3B8)),
          SizedBox(height: 10),
          Text(
            'لا توجد سجلات تدقيق مسجلة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF0A1F44)),
          ),
        ],
      ),
    );
  }
}
