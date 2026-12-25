// ============================================================
// A2Z HORIZON — الضمانات المالية الشخصية (Escrow Review)
// تغطية كاملة لإجراءات /api/escrow:
//   list / detail / review / prepare / release-review / release /
//   cancel / operation-status
// دورة ثنائية الطور: معاينة (تصدر idempotencyKey + reviewToken) ← تأكيد
// بنفس المفتاح ← متابعة الحالة عبر operation-status (تحديث تلقائي كل 5 ثوان).
// الضمان حجز مالك مستلم بنفس البلد والعملة — لا تحرير خارج تفويض المالك.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';

class AdminEscrowReviewView extends StatefulWidget {
  const AdminEscrowReviewView({super.key});

  @override
  State<AdminEscrowReviewView> createState() => _AdminEscrowReviewViewState();
}

class _AdminEscrowReviewViewState extends State<AdminEscrowReviewView> {
  int _activeTab = 0;
  int _reloadTick = 0;

  static const _tabLabels = ['ضماناتي', 'ضمان جديد', 'حالة العملية'];
  static const _tabIcons = [
    Icons.lock_rounded,
    Icons.enhanced_encryption_rounded,
    Icons.manage_search_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.me == null) {
      return Scaffold(
        appBar: A2ZAppBar(title: 'الضمانات المالية'),
        body: const Center(
          child: Text('يرجى تسجيل الدخول أولاً — هذه الشاشة تعمل بالخادم فقط',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
        ),
      );
    }

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'الضمانات المالية (Escrow)',
        subtitle: 'حجز شخصي بنفس البلد والعملة — تحرير بمعاينة وتأكيد',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث البيانات من الخادم',
            onPressed: () => setState(() => _reloadTick++),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: A2Z.surfaceOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: DropdownButtonFormField<int>(
              key: ValueKey('esc-tab-$_activeTab'),
              initialValue: _activeTab,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'تبويب الضمانات',
                prefixIcon: Icon(_tabIcons[_activeTab], size: 18),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: [
                for (var i = 0; i < _tabLabels.length; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Row(children: [
                      Icon(_tabIcons[i], size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_tabLabels[i])),
                    ]),
                  ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _activeTab = v);
              },
            ),
          ),
          Divider(height: 1, color: A2Z.lineOf(context)),
          Expanded(
            child: IndexedStack(
              index: _activeTab,
              children: [
                _EscrowListTab(key: ValueKey('esc-list-$_reloadTick')),
                _EscrowNewTab(key: ValueKey('esc-new-$_reloadTick')),
                const _EscrowOperationStatusTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شريط متابعة العملية ثنائية الطور — مفتاح + حالة + تحديث تلقائي
// ============================================================
class EscrowOpTracker {
  final AdminFinApi api;
  final void Function(VoidCallback refresh) onStateChanged;
  Timer? _timer;
  String? key;
  String? label;
  Map<String, dynamic>? status;
  bool polling = false;

  EscrowOpTracker(this.api, this.onStateChanged);

  void start(String newKey, String newLabel) {
    _timer?.cancel();
    key = newKey;
    label = newLabel;
    status = null;
    polling = true;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => poll());
    poll();
  }

  Future<void> poll() async {
    final k = key;
    if (k == null) return;
    try {
      final res = await api.escrowOperationStatus(key: k);
      status = res;
      if (serverBool(res['found'])) {
        stopPolling(keepStatus: true);
      }
    } catch (_) {
      // خطأ الشبكة يُعاد في الدورة التالية — لا إسقاط صامت للحالة
    }
    onStateChanged(() {});
  }

  void stopPolling({bool keepStatus = false}) {
    _timer?.cancel();
    _timer = null;
    polling = false;
    if (!keepStatus) status = null;
    onStateChanged(() {});
  }

  /// إغلاق شريط المتابعة: يوقف المؤقت ويمسح المفتاح والحالة معاً
  void dismiss() {
    _timer?.cancel();
    _timer = null;
    polling = false;
    key = null;
    label = null;
    status = null;
    onStateChanged(() {});
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}

/// شريط حالة العملية: معرّف العملية + حالتها + زر تحديث + مؤشر التحديث التلقائي
class EscrowOpBanner extends StatelessWidget {
  final EscrowOpTracker tracker;
  final VoidCallback onDismiss;

  const EscrowOpBanner({super.key, required this.tracker, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final st = tracker.status ?? const <String, dynamic>{};
    final found = serverBool(st['found']);
    final receipt = serverMap(st['receipt']);
    final escrow = serverMap(receipt['receipt']);
    final operation = serverText(st, 'operation');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: found ? A2Z.okSoftOf(context) : A2Z.infoSoftOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: (found ? A2Z.okOf(context) : A2Z.infoOf(context)).withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                found ? Icons.verified_rounded : Icons.autorenew_rounded,
                size: 18,
                color: found ? A2Z.okOf(context) : A2Z.infoOf(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${tracker.label ?? 'عملية ضمان'} — ${found ? 'مكتملة ومسجلة' : 'قيد المتابعة'}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                ),
              ),
              if (tracker.polling)
                const SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'تحديث الحالة الآن',
                icon: const Icon(Icons.refresh_rounded, size: 18),
                onPressed: () => tracker.poll(),
              ),
              IconButton(
                tooltip: 'إغلاق الشريط',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: onDismiss,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('مفتاح العملية: ${tracker.key ?? '—'}',
              style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: A2Z.inkSoftOf(context))),
          if (operation.isNotEmpty)
            Text('المسار: $operation', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
          if (found && serverText(escrow, 'status').isNotEmpty)
            Text('حالة الضمان النهائية: ${serverText(escrow, 'status')}',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
          if (!found)
            Text('لم يُعثر على إيصال مكتمل لهذا المفتاح بعد — يُعاد الفحص تلقائياً كل 5 ثوان',
                style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
        ],
      ),
    );
  }
}

// ============================================================
// 1) ضماناتي — escrow/list + detail + release-review + release + cancel
// ============================================================
class _EscrowListTab extends StatefulWidget {
  const _EscrowListTab({super.key});

  @override
  State<_EscrowListTab> createState() => _EscrowListTabState();
}

class _EscrowListTabState extends State<_EscrowListTab> {
  final api = AdminFinApi.instance;
  List<Map<String, dynamic>> items = [];
  String? error;
  String? notice;
  bool busy = false;
  bool acting = false;
  late final EscrowOpTracker tracker;

  @override
  void initState() {
    super.initState();
    tracker = EscrowOpTracker(api, (f) {
      if (mounted) f();
    });
    load();
  }

  @override
  void dispose() {
    tracker.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await api.escrowList();
      if (!mounted) return;
      setState(() => items = serverRows(res['items']));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---------- تفصيل ضمان (escrow/detail) ----------
  Future<void> showDetail(Map<String, dynamic> row) async {
    final escrowId = serverText(row, 'id');
    try {
      final res = await api.escrowDetail(escrowId: escrowId);
      if (!mounted) return;
      final current = serverMap(res['current']);
      _showEscrowDialog('تفصيل الضمان من الخادم', current);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  void _showEscrowDialog(String title, Map<String, dynamic> v) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(label: 'العنوان', value: serverText(v, 'title'), icon: Icons.label_rounded),
              ServerInfoRow(
                  label: 'المبلغ',
                  value: '${serverMoney(v['amount'])} ${serverText(v, 'currency')}',
                  icon: Icons.attach_money_rounded,
                  valueColor: A2Z.warnOf(context)),
              ServerInfoRow(label: 'الحالة الفعلية', value: serverText(v, 'effectiveStatus'), icon: Icons.flag_rounded),
              ServerInfoRow(label: 'المستلم', value: serverText(v, 'recipientName'), icon: Icons.person_rounded),
              ServerInfoRow(
                  label: 'هاتف المستلم (آخر 4)', value: serverText(v, 'recipientPhoneHint'), icon: Icons.phone_rounded),
              ServerInfoRow(label: 'البلد', value: serverText(v, 'countryCode'), icon: Icons.public_rounded),
              ServerInfoRow(label: 'المدة (أيام)', value: serverText(v, 'durationDays'), icon: Icons.timelapse_rounded),
              ServerInfoRow(label: 'أُنشئ', value: serverText(v, 'createdAt'), icon: Icons.schedule_rounded),
              ServerInfoRow(label: 'ينتهي', value: serverText(v, 'expiresAt'), icon: Icons.timer_outlined),
              if (serverText(v, 'note').isNotEmpty)
                ServerInfoRow(label: 'الملاحظة', value: serverText(v, 'note'), icon: Icons.notes_rounded),
              if (serverText(v, 'releaseEntryNumber').isNotEmpty)
                ServerInfoRow(
                    label: 'قيد التحرير', value: serverText(v, 'releaseEntryNumber'), icon: Icons.receipt_long_rounded),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  // ---------- تحرير الضمان: معاينة (release-review) ثم تأكيد (release) ----------
  Future<void> releaseFlow(Map<String, dynamic> row) async {
    final escrowId = serverText(row, 'id');
    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    Map<String, dynamic>? review;
    try {
      review = await api.escrowReleaseReview(escrowId: escrowId);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
      if (mounted) setState(() => acting = false);
      return;
    }
    if (!mounted) return;
    setState(() => acting = false);

    final current = serverMap(review['current']);
    final key = serverText(review, 'idempotencyKey');
    final token = serverText(review, 'reviewToken');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('معاينة تحرير الضمان ${serverText(row, 'title')}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(
                  label: 'مبلغ التحرير',
                  value: '${serverMoney(review!['releaseAmount'])} ${serverText(current, 'currency')}',
                  icon: Icons.lock_open_rounded,
                  valueColor: A2Z.okOf(context)),
              ServerInfoRow(label: 'الرسوم', value: serverMoney(review['feeAmount']), icon: Icons.percent_rounded),
              ServerInfoRow(
                  label: 'المستلم',
                  value: '${serverText(current, 'recipientName')} (${serverText(current, 'recipientPhoneHint')})',
                  icon: Icons.person_rounded),
              ServerInfoRow(
                  label: 'صلاحية المعاينة', value: serverText(review, 'expiresAt'), icon: Icons.timer_outlined),
              ServerInfoRow(label: 'مفتاح العملية', value: key, icon: Icons.vpn_key_rounded),
              const SizedBox(height: 8),
              const Text(
                'التحرير ينفّذ تحويلاً نهائياً للمبلغ من جيبك إلى جيب المستلم داخل معاملة واحدة —',
                style: TextStyle(fontSize: 11.5, height: 1.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد التحرير')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => acting = true);
    try {
      final res = await api.escrowRelease(escrowId: escrowId, reviewToken: token, idempotencyKey: key);
      if (!mounted) return;
      final receipt = serverMap(res['receipt']);
      tracker.start(key, 'تحرير الضمان ${serverText(row, 'title')}');
      setState(() => notice =
          'نُفّذ التحرير — قيد التحرير ${serverText(receipt, 'releaseEntryNumber')}');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  // ---------- إلغاء ضمان محتجز (cancel) ----------
  Future<void> cancelFlow(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('إلغاء الضمان ${serverText(row, 'title')}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: Text(
          'يفك الحجز ويعيد ${serverMoney(row['amount'])} ${serverText(row, 'currency')} متاحاً في جيبك — دون تحويل للمستلم.',
          style: const TextStyle(fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إلغاء الضمان')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    try {
      final res = await api.escrowCancel(escrowId: serverText(row, 'id'));
      if (!mounted) return;
      final receipt = serverMap(res['receipt']);
      setState(() => notice = 'أُلغي الضمان — الحالة ${serverText(receipt, 'status')}');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy && items.isEmpty) const LoadingView(label: 'جارٍ جلب الضمانات من الخادم…'),
          if (error != null) ServerNotice(message: error!),
          if (notice != null) ServerNotice(message: notice!, error: false),
          if (tracker.key != null)
            EscrowOpBanner(
              tracker: tracker,
              onDismiss: () => setState(() => tracker.dismiss()),
            ),
          ServerSectionHeader(
              title: 'ضماناتي (${items.length})',
              icon: Icons.lock_rounded,
              subtitle: 'أنا مالك الضمان أو مستلمه — التحديث المباشر من الخادم'),
          if (items.isEmpty && !busy)
            const ServerEmpty(
              title: 'لا توجد ضمانات',
              sub: 'الضمانات الشخصية تُنشئ من تبويب «ضمان جديد» — ولا يُحرر ضمان خارج تفويض المالك',
              icon: Icons.lock_outline_rounded,
            ),
          for (final row in items) _buildEscrowCard(context, row),
        ],
      ),
    );
  }

  Widget _buildEscrowCard(BuildContext context, Map<String, dynamic> row) {
    final status = serverText(row, 'status');
    final effective = serverText(row, 'effectiveStatus');
    final held = serverBool(row['holdActive']);
    final expiredAwaiting = effective == 'EXPIRED_AWAITING_RELEASE';

    return ServerCard(
      borderColor: (expiredAwaiting
              ? A2Z.destructiveOf(context)
              : held
                  ? A2Z.warnOf(context)
                  : A2Z.okOf(context))
          .withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                    color: (held ? A2Z.warnOf(context) : A2Z.okOf(context)).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9)),
                child: Icon(
                    held ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 17,
                    color: held ? A2Z.warnOf(context) : A2Z.okOf(context)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(serverText(row, 'title'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              StatusChip(
                expiredAwaiting ? 'منتهٍ بانتظار الإلغاء' : (held ? 'محتجز' : status),
                tone: expiredAwaiting ? 'bad' : (held ? 'warn' : 'ok'),
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'المبلغ المحجوز',
              value: '${serverMoney(row['amount'])} ${serverText(row, 'currency')}',
              icon: Icons.savings_rounded,
              valueColor: A2Z.warnOf(context)),
          ServerInfoRow(label: 'المستلم', value: serverText(row, 'recipientName'), icon: Icons.person_rounded),
          ServerInfoRow(
              label: 'هاتف المستلم (آخر 4)', value: serverText(row, 'recipientPhoneHint'), icon: Icons.phone_rounded),
          ServerInfoRow(label: 'البلد / المدة', value: '${serverText(row, 'countryCode')} • ${serverText(row, 'durationDays')} يوم', icon: Icons.public_rounded),
          ServerInfoRow(label: 'أُنشئ', value: _short(serverText(row, 'createdAt')), icon: Icons.schedule_rounded),
          ServerInfoRow(
              label: 'ينتهي',
              value: _short(serverText(row, 'expiresAt')),
              icon: Icons.timer_outlined,
              valueColor: expiredAwaiting ? A2Z.destructiveOf(context) : null),
          if (serverText(row, 'releaseEntryNumber').isNotEmpty)
            ServerInfoRow(
                label: 'قيد التحرير', value: serverText(row, 'releaseEntryNumber'), icon: Icons.receipt_long_rounded),
          const Divider(height: 16),
          if (acting)
            const Center(
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => showDetail(row),
                  icon: const Icon(Icons.manage_search_rounded, size: 16),
                  label: const Text('التفصيل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
                if (serverBool(row['ownerCanRequestRelease']))
                  FilledButton.icon(
                    onPressed: () => releaseFlow(row),
                    icon: const Icon(Icons.lock_open_rounded, size: 16),
                    label: const Text('معاينة وتحرير', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                  ),
                if (serverBool(row['ownerCanCancel']))
                  OutlinedButton.icon(
                    onPressed: () => cancelFlow(row),
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('إلغاء الضمان', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static String _short(String iso) =>
      iso.length > 16 ? iso.substring(0, 16).replaceFirst('T', ' ') : (iso.isEmpty ? '—' : iso);
}

// ============================================================
// 2) ضمان جديد — escrow/review ثم escrow/prepare
// ============================================================
class _EscrowNewTab extends StatefulWidget {
  const _EscrowNewTab({super.key});

  @override
  State<_EscrowNewTab> createState() => _EscrowNewTabState();
}

class _EscrowNewTabState extends State<_EscrowNewTab> {
  final api = AdminFinApi.instance;
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _durationCtrl = TextEditingController(text: '7');

  List<Map<String, dynamic>> myPockets = [];
  String? fromPocketId;
  Map<String, dynamic>? receiver;
  String? receiverPocketId;
  String? receiverError;
  bool lookingUp = false;
  String? error;
  String? notice;
  bool busy = false;
  bool acting = false;
  late final EscrowOpTracker tracker;

  @override
  void initState() {
    super.initState();
    tracker = EscrowOpTracker(api, (f) {
      if (mounted) f();
    });
    loadPockets();
  }

  @override
  void dispose() {
    tracker.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    _durationCtrl.dispose();
    super.dispose();
  }

  String get _selectedCurrency {
    for (final p in myPockets) {
      if (serverText(p, 'id') == fromPocketId) return serverText(p, 'currency');
    }
    return '';
  }

  Future<void> loadPockets() async {
    setState(() => busy = true);
    try {
      final res = await api.walletPockets();
      if (!mounted) return;
      final wallet = serverMap(res['wallet']);
      final pockets = serverRows(wallet['pockets'])
          .where((p) => serverText(p, 'pocketNumber') != 'POCKET_4' && serverText(p, 'currency').isNotEmpty)
          .toList();
      setState(() {
        myPockets = pockets;
        fromPocketId ??= pockets.isNotEmpty ? serverText(pockets.first, 'id') : null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---------- بحث المستلم بالهاتف (/auth/lookup) ----------
  Future<void> lookupReceiver() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty || !RegExp(r'^\d{4,15}$').hasMatch(phone)) {
      setState(() => receiverError = 'أدخل رقم هاتف المستلم (4-15 رقماً)');
      return;
    }
    setState(() {
      lookingUp = true;
      receiverError = null;
    });
    try {
      final res = await api.lookupByPhone(phone: phone);
      if (!mounted) return;
      final user = serverMap(res['user']);
      final wallet = serverMap(res['wallet']);
      final pockets = serverRows(wallet['pockets']);
      final sameCurrency = pockets.where((p) => serverText(p, 'currency') == _selectedCurrency).toList();
      if (pockets.isEmpty || sameCurrency.isEmpty) {
        setState(() {
          receiver = null;
          receiverPocketId = null;
          receiverError = 'المستلم لا يملك جيب استلام بنفس عملة الجيب المختار ($_selectedCurrency)';
        });
        return;
      }
      setState(() {
        receiver = user;
        receiverPocketId = serverText(sameCurrency.first, 'id');
        receiverError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          receiver = null;
          receiverPocketId = null;
          receiverError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => lookingUp = false);
    }
  }

  // ---------- الطور الأول: المعاينة ----------
  Future<void> startReview() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || title.length > 120) {
      toast(context, 'أدخل عنوان الضمان (حتى 120 حرفاً)', error: true);
      return;
    }
    final duration = int.tryParse(_durationCtrl.text.trim());
    if (duration == null || duration < 1 || duration > 30) {
      toast(context, 'صلاحية الضمان من يوم إلى ثلاثين يوماً', error: true);
      return;
    }
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    if (amount.isEmpty ||
        double.tryParse(amount) == null ||
        (double.tryParse(amount) ?? 0) <= 0 ||
        !RegExp(r'^(0|[1-9]\d{0,11})(\.\d{1,8})?$').hasMatch(amount)) {
      toast(context, 'أدخل مبلغاً صحيحاً موجباً بدقة العملة', error: true);
      return;
    }
    if (fromPocketId == null) {
      toast(context, 'اختر جيب الضمان من جيوبك', error: true);
      return;
    }
    if (receiverPocketId == null) {
      toast(context, 'ابحث عن المستلم أولاً لاختيار جيب استلامه', error: true);
      return;
    }

    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    Map<String, dynamic>? review;
    try {
      review = await api.escrowReview(
        fromPocketId: fromPocketId!,
        toPocketId: receiverPocketId!,
        recipientPhone: _phoneCtrl.text.trim(),
        currency: _selectedCurrency,
        amount: amount,
        note: _noteCtrl.text.trim(),
        title: title,
        durationDays: duration,
      );
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
      if (mounted) setState(() => acting = false);
      return;
    }
    if (!mounted) return;
    setState(() => acting = false);
    await _confirmPrepare(review);
  }

  // ---------- الطور الثاني: التأكيد بنفس مفتاح المعاينة ----------
  Future<void> _confirmPrepare(Map<String, dynamic> review) async {
    final key = serverText(review, 'idempotencyKey');
    final token = serverText(review, 'reviewToken');
    final receiverUserId = serverText(review, 'receiverUserId');
    final countryCode = serverText(review, 'countryCode');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('معاينة الضمان قبل الحجز', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(label: 'المستلم', value: serverText(review, 'receiverName'), icon: Icons.person_rounded),
              ServerInfoRow(
                  label: 'المبلغ',
                  value: '${serverMoney(review['amount'])} ${serverText(review, 'currency')}',
                  icon: Icons.attach_money_rounded,
                  valueColor: A2Z.warnOf(context)),
              ServerInfoRow(
                  label: 'البلد / العملة',
                  value: '${serverText(review, 'countryCode')} • ${serverText(review, 'currency')}',
                  icon: Icons.public_rounded),
              ServerInfoRow(
                  label: 'المتاح في الجيب', value: serverMoney(review['availableFrom']), icon: Icons.savings_rounded),
              ServerInfoRow(label: 'المدة', value: '${serverText(review, 'durationDays')} يوم', icon: Icons.timelapse_rounded),
              ServerInfoRow(label: 'صلاحية المعاينة', value: serverText(review, 'expiresAt'), icon: Icons.timer_outlined),
              ServerInfoRow(label: 'مفتاح العملية', value: key, icon: Icons.vpn_key_rounded),
              const SizedBox(height: 8),
              const Text(
                'الحجز يقفل المبلغ في جيبك حتى التحرير أو الإلغاء أو انتهاء الصلاحية —',
                style: TextStyle(fontSize: 11.5, height: 1.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد الحجز')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => acting = true);
    try {
      await api.escrowPrepare(
        fromPocketId: fromPocketId!,
        toPocketId: receiverPocketId!,
        recipientPhone: _phoneCtrl.text.trim(),
        currency: _selectedCurrency,
        amount: _amountCtrl.text.trim().replaceAll(',', ''),
        note: _noteCtrl.text.trim(),
        title: _titleCtrl.text.trim(),
        durationDays: int.tryParse(_durationCtrl.text.trim()) ?? 7,
        expectedReceiverUserId: receiverUserId,
        expectedCountryCode: countryCode,
        reviewToken: token,
        idempotencyKey: key,
      );
      if (!mounted) return;
      tracker.start(key, 'حجز الضمان ${_titleCtrl.text.trim()}');
      setState(() => notice = 'ثُبّت الحجز — انظر شريط متابعة العملية أسفل');
      _amountCtrl.clear();
      _noteCtrl.clear();
      await loadPockets();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        if (notice != null) ServerNotice(message: notice!, error: false),
        if (tracker.key != null)
          EscrowOpBanner(
            tracker: tracker,
            onDismiss: () => setState(() => tracker.dismiss()),
          ),
        if (busy) const LinearProgressIndicator(minHeight: 2),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'ضمان جديد (معاينة ← حجز)',
                icon: Icons.enhanced_encryption_rounded,
                subtitle: 'حجز مالك مستلم بنفس البلد والعملة — دورة ثنائية الطور بمفتاح معاينة موثّق',
              ),
              const SizedBox(height: 12),
              if (myPockets.isEmpty && busy)
                Text('جارٍ جلب جيوبك من الخادم…',
                    style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
              if (myPockets.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey('esc-new-pocket-$fromPocketId'),
                  initialValue: fromPocketId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'جيب الضمان (المصدر)',
                    prefixIcon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
                    border: const OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => myPockets
                      .map((p) => Text(
                            '${serverText(p, 'pocketNumber')} • ${serverText(p, 'currency')} (${serverMoney(p['cashBalance'])})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ))
                      .toList(),
                  items: myPockets
                      .map((p) => DropdownMenuItem(
                            value: serverText(p, 'id'),
                            child: Text(
                                '${serverText(p, 'pocketNumber')} • ${serverText(p, 'currency')} — متاح ${serverMoney(p['available'] ?? p['cashBalance'])}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() {
                    fromPocketId = v;
                    receiver = null;
                    receiverPocketId = null;
                  }),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'هاتف المستلم',
                        prefixIcon: Icon(Icons.phone_rounded, size: 20),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: lookingUp ? null : lookupReceiver,
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    child: lookingUp
                        ? const SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('بحث'),
                  ),
                ],
              ),
              if (receiverError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(receiverError!,
                      style: TextStyle(fontSize: 11.5, color: A2Z.destructiveOf(context), fontWeight: FontWeight.w700)),
                ),
              if (receiver != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: A2Z.okSoftOf(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      'المستلم: ${serverText(receiver!, 'fullName')} — جيب الاستلام بنفس العملة مختار تلقائياً',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context)),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,8}')),
                ],
                decoration: InputDecoration(
                  labelText: 'المبلغ المحجوز ($_selectedCurrency)',
                  prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'عنوان الضمان (إلزامي)',
                  prefixIcon: Icon(Icons.label_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة (اختيارية — حتى 120 حرفاً)',
                  prefixIcon: Icon(Icons.notes_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _durationCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                decoration: const InputDecoration(
                  labelText: 'المدة بالأيام (1-30)',
                  prefixIcon: Icon(Icons.timelapse_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: acting ? 'جارٍ المعاينة…' : 'معاينة الضمان (الطور الأول)',
                icon: Icons.search_rounded,
                onPressed: acting ? null : startReview,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
// 3) حالة عملية ضمان — GET /escrow/operation-status?key=
// ============================================================
class _EscrowOperationStatusTab extends StatefulWidget {
  const _EscrowOperationStatusTab();

  @override
  State<_EscrowOperationStatusTab> createState() => _EscrowOperationStatusTabState();
}

class _EscrowOperationStatusTabState extends State<_EscrowOperationStatusTab> {
  final api = AdminFinApi.instance;
  final _keyCtrl = TextEditingController();
  Map<String, dynamic>? result;
  String? error;
  bool querying = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> query() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) {
      toast(context, 'أدخل مفتاح العملية', error: true);
      return;
    }
    setState(() {
      querying = true;
      error = null;
    });
    try {
      final res = await api.escrowOperationStatus(key: key);
      if (!mounted) return;
      setState(() => result = res);
      _timer?.cancel();
      if (!serverBool(res['found'])) {
        _timer = Timer.periodic(const Duration(seconds: 5), (_) => query());
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => querying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = serverBool(result?['found']);
    final receipt = serverMap(result?['receipt']);
    final escrow = serverMap(receipt['receipt']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'حالة عملية ضمان مؤرشفة',
                icon: Icons.manage_search_rounded,
                subtitle: 'الإيصال الدائم للمفتاح نفسه بعد اكتمال أي عملية ضمان (حجز/تحرير/إلغاء)',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _keyCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'مفتاح العملية (idempotencyKey)',
                  prefixIcon: Icon(Icons.vpn_key_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: querying ? 'جارٍ الاستعلام…' : 'استعلام الحالة',
                icon: Icons.search_rounded,
                onPressed: querying ? null : query,
              ),
              if (!found && result != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'لم يُعثر على إيصال مكتمل — إعادة فحص تلقائية كل 5 ثوان',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
        if (result != null)
          ServerCard(
            borderColor: (found ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(title: 'نتيجة الاستعلام', icon: Icons.output_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(
                    label: 'وُجد إيصال مكتمل',
                    value: found ? 'نعم' : 'لا',
                    icon: Icons.search_rounded,
                    valueColor: found ? A2Z.okOf(context) : A2Z.warnOf(context)),
                if (serverText(result!, 'operation').isNotEmpty)
                  ServerInfoRow(label: 'المسار', value: serverText(result!, 'operation'), icon: Icons.route_rounded),
                if (serverText(result!, 'requestHash').isNotEmpty)
                  ServerInfoRow(
                      label: 'بصمة الطلب',
                      value: serverText(result!, 'requestHash'),
                      icon: Icons.fingerprint_rounded),
                if (found && escrow.isNotEmpty) ...[
                  const Divider(height: 16),
                  const ServerSectionHeader(title: 'إيصال الضمان', icon: Icons.receipt_long_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(label: 'العنوان', value: serverText(escrow, 'title'), icon: Icons.label_rounded),
                  ServerInfoRow(
                      label: 'المبلغ',
                      value: '${serverMoney(escrow['amount'])} ${serverText(escrow, 'currency')}',
                      icon: Icons.attach_money_rounded),
                  ServerInfoRow(
                      label: 'الحالة', value: serverText(escrow, 'status'), icon: Icons.flag_rounded, valueColor: A2Z.okOf(context)),
                  ServerInfoRow(label: 'المستلم', value: serverText(escrow, 'recipientName'), icon: Icons.person_rounded),
                  if (serverText(escrow, 'releaseEntryNumber').isNotEmpty)
                    ServerInfoRow(
                        label: 'قيد التحرير', value: serverText(escrow, 'releaseEntryNumber'), icon: Icons.receipt_rounded),
                ],
              ],
            ),
          ),
        if (result == null)
          const ServerEmpty(
            title: 'لم يُستعلم عن عملية بعد',
            sub: 'أدخل مفتاح العملية — يظهر في شريط المتابعة بعد كل حجز/تحرير/إلغاء',
            icon: Icons.manage_search_rounded,
          ),
      ],
    );
  }
}
