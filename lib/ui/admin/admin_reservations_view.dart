// ============================================================
// A2Z HORIZON — شاشة حجوزات الأموال (Fund Reservations)
// تغطية كاملة لإجراءات الخادم:
//   1) reservations — الحجوزات النشطة والمنتهية (المواصفة 5.1) (GET)
//   2) reservation-release — تحرير حجز يدوي بشرط المبرر (POST)
// الحجز يمنع صرف المبلغ المحجوز من أي عملية أخرى حتى تحريره.
// ============================================================

import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';

class AdminReservationsView extends StatefulWidget {
  const AdminReservationsView({super.key});

  @override
  State<AdminReservationsView> createState() => _AdminReservationsViewState();
}

class _AdminReservationsViewState extends State<AdminReservationsView> {
  final api = AdminFinApi.instance;
  List<Map<String, dynamic>> reservations = [];
  String _filter = 'ALL';
  String? error;
  String? notice;
  bool busy = false;
  bool releasing = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await api.reservations();
      if (!mounted) return;
      setState(() => reservations = serverRows(res['reservations']));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'ALL') return reservations;
    return reservations.where((r) => serverText(r, 'status') == _filter).toList();
  }

  static const _statusInfo = {
    'ACTIVE': {'text': 'نشط', 'tone': 'info'},
    'CAPTURED': {'text': 'خصم ونُفذ', 'tone': 'ok'},
    'RELEASED': {'text': 'محرر', 'tone': 'mute'},
  };

  Future<void> releaseReservation(Map<String, dynamic> r) async {
    final payment = serverMap(r['payment']);
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('تحرير الحجز ${serverText(r, 'reservationNumber')}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تحرير إداري لحجز ${serverMoney(r['amount'])} ${serverText(r, 'currency')} '
              'عن الدفع ${serverText(payment, 'paymentNumber')}${serverText(payment, 'beneficiaryLabel').isNotEmpty ? ' (${serverText(payment, 'beneficiaryLabel')})' : ''}.\n'
              'المبرر إلزامي ويُختم بالسجل: «تحرير إداري: …»',
              style: const TextStyle(fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'سبب التحرير (إلزامي)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تحرير الحجز')),
        ],
      ),
    );
    if (ok != true) return;
    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) {
      toast(context, 'أدخل سبب تحرير الحجز — المبرر إلزامي', error: true);
      return;
    }
    setState(() {
      releasing = true;
      error = null;
      notice = null;
    });
    try {
      await api.reservationRelease(paymentId: serverText(r, 'paymentId'), reason: reason);
      if (!mounted) return;
      setState(() => notice = 'حُرر الحجز ${serverText(r, 'reservationNumber')} — عاد المبلغ متاحاً للصرف');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => releasing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = reservations.where((r) => serverText(r, 'status') == 'ACTIVE').length;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'حجوزات الأموال (Fund Reservations)',
        subtitle: '$active حجزاً نشطاً يمنع صرف المبالغ المحجوزة',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث من الخادم',
            onPressed: busy ? null : load,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy && reservations.isEmpty) const LoadingView(label: 'جارٍ جلب الحجوزات من الخادم…'),
          if (error != null) ServerNotice(message: error!),
          if (notice != null) ServerNotice(message: notice!, error: false),

          // فلاتر الحالة
          DropdownButtonFormField<String>(
            key: ValueKey('rsv-filter-$_filter'),
            initialValue: _filter,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            decoration: InputDecoration(
              labelText: 'فلتر حالة الحجز',
              prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            items: [
              DropdownMenuItem(
                value: 'ALL',
                child: Text('الكل (${reservations.length})'),
              ),
              DropdownMenuItem(
                value: 'ACTIVE',
                child: Text('نشطة ($active)'),
              ),
              DropdownMenuItem(
                value: 'CAPTURED',
                child: Text(
                    'مخصومة (${reservations.where((r) => serverText(r, 'status') == 'CAPTURED').length})'),
              ),
              DropdownMenuItem(
                value: 'RELEASED',
                child: Text(
                    'محررة (${reservations.where((r) => serverText(r, 'status') == 'RELEASED').length})'),
              ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _filter = v);
            },
          ),
          const SizedBox(height: 14),

          if (_filtered.isEmpty && !busy)
            const ServerEmpty(
              title: 'لا توجد حجوزات في هذا التبويب',
              sub: 'الحجوزات تُنشئ من الدفعات المحجوزة (فنادق/مشاورات/شحن بين الدول) على الخادم',
              icon: Icons.lock_clock_rounded,
            ),
          for (final r in _filtered) _buildReservationCard(context, r),
        ],
      ),
    );
  }

  Widget _buildReservationCard(BuildContext context, Map<String, dynamic> r) {
    final status = serverText(r, 'status');
    final info = _statusInfo[status] ?? {'text': status, 'tone': 'mute'};
    final payment = serverMap(r['payment']);
    final expiresAt = serverText(r, 'expiresAt');
    final isExpired = status == 'ACTIVE' && expiresAt.isNotEmpty && _isPast(expiresAt);

    return ServerCard(
      borderColor: (isExpired ? A2Z.warnOf(context) : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(serverText(r, 'reservationNumber'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'monospace'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              StatusChip(
                isExpired ? 'نشط منتهي الصلاحية' : info['text']!,
                tone: isExpired ? 'warn' : info['tone']!,
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'المبلغ المحجوز',
              value: '${serverMoney(r['amount'])} ${serverText(r, 'currency')}',
              icon: Icons.lock_rounded,
              valueColor: status == 'ACTIVE' ? A2Z.warnOf(context) : A2Z.inkOf(context)),
          ServerInfoRow(
              label: 'الدفع المرتبط',
              value: serverText(payment, 'paymentNumber').isNotEmpty
                  ? serverText(payment, 'paymentNumber')
                  : '—',
              icon: Icons.payment_rounded),
          if (serverText(payment, 'beneficiaryLabel').isNotEmpty)
            ServerInfoRow(
                label: 'المستفيد', value: serverText(payment, 'beneficiaryLabel'), icon: Icons.person_outline_rounded),
          ServerInfoRow(
              label: 'حالة الدفع', value: serverText(payment, 'status'), icon: Icons.traffic_rounded),
          if (serverText(r, 'purpose').isNotEmpty)
            ServerInfoRow(label: 'الغرض', value: serverText(r, 'purpose'), icon: Icons.category_rounded),
          ServerInfoRow(label: 'أُنشئ', value: _short(serverText(r, 'createdAt')), icon: Icons.schedule_rounded),
          ServerInfoRow(
              label: 'ينتهي',
              value: _short(expiresAt),
              icon: Icons.timer_outlined,
              valueColor: isExpired ? A2Z.destructiveOf(context) : null),
          if (status != 'ACTIVE')
            ServerInfoRow(
                label: 'حُسم',
                value: _short(serverText(r, 'resolvedAt')),
                icon: Icons.done_all_rounded),

          if (status == 'ACTIVE') ...[
            const Divider(height: 16),
            if (releasing)
              const Center(
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)))
            else
              ServerSecondaryButton(
                label: isExpired ? 'تحرير الحجز المنتهي بمبرر' : 'تحرير إداري بمبرر',
                icon: Icons.lock_open_rounded,
                onPressed: () => releaseReservation(r),
              ),
          ],
        ],
      ),
    );
  }

  static bool _isPast(String iso) {
    final dt = DateTime.tryParse(iso);
    return dt != null && dt.isBefore(DateTime.now());
  }

  static String _short(String iso) =>
      iso.length > 16 ? iso.substring(0, 16).replaceFirst('T', ' ') : (iso.isEmpty ? '—' : iso);
}
