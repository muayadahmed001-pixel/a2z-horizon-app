// ============================================================
// A2Z HORIZON — بوابة وكيل التغذية (REQ العميل 28/11)
// محفظة الوكيل: ثلاثة جيوب بجانب المحفظة الشخصية
// التغذية للمستخدمين • الاسترداد النقدي • التسويات مع الإدارة
// لا خدمات أخرى ولا تغذية ذاتية — مفعّلة للوكيل حصراً
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class AgentPortal extends StatefulWidget {
  const AgentPortal({super.key});

  @override
  State<AgentPortal> createState() => _AgentPortalState();
}

class _AgentPortalState extends State<AgentPortal> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  String _requestFilter = 'PENDING';

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF3F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF065F46),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('محفظة الوكيل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17)),
            Text(
              'تغذية • استرداد • تسوية — لا خدمات أخرى',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Colors.white.withValues(alpha: 0.85)),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: () => app.bump(),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5),
          unselectedLabelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700, fontSize: 12.5),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.65),
          tabs: const [
            Tab(text: 'الطلبات'),
            Tab(text: 'عمليات مباشرة'),
            Tab(text: 'التسويات'),
            Tab(text: 'السجل'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _RequestsTab(filter: _requestFilter, onFilter: (f) => setState(() => _requestFilter = f)),
          _DirectOpsTab(mode: 'FUND'),
          _SettlementsTab(),
          _HistoryTab(),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب الطلبات: قائمة طلبات التغذية/الاسترداد مع اعتماد/رفض
// ============================================================
class _RequestsTab extends StatelessWidget {
  final String filter;
  final ValueChanged<String> onFilter;
  const _RequestsTab({required this.filter, required this.onFilter});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: app.fetchAgentRequests(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFF059669)));
          }
          if (snap.hasError) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                _ErrorCard(message: 'تعذر جلب الطلبات — تحقق من الاتصال بالخادم ثم اسحب للتحديث'),
              ],
            );
          }
          final all = snap.data ?? [];
          final requests = filter == 'ALL' ? all : all.where((r) => (r['status'] ?? '') == filter).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: [
              _WalletCard(),
              const SizedBox(height: 12),
              _FilterChips(active: filter, onTap: onFilter),
              const SizedBox(height: 12),
              if (requests.isEmpty)
                const _EmptyCard(message: 'لا توجد طلبات في هذا التصنيف')
              else
                ...requests.map((r) => _RequestCard(request: r)),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_rounded, color: Color(0xFF059669), size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'الاعتماد ينفذ قيداً مزدوجاً حقيقياً فوراً: التغذية خصم من جليبتك وإضافة لجيب المستخدم، والاسترداد العكس مع صرفك النقدي. لا يمكن التغذية لحسابك الشخصي مطلقاً.',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF065F46), height: 1.6, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// بطاقة محفظة الوكيل: الجيوب الثلاثة + معلقة
// ============================================================
class _WalletCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return FutureBuilder<Map<String, dynamic>>(
      future: app.fetchAgentWallet(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator(minHeight: 3, color: Color(0xFF059669));
        }
        if (snap.hasError || !snap.hasData) {
          return const _ErrorCard(message: 'تعذر جلب محفظة الوكيل — تحقق من الاتصال');
        }
        final data = snap.data!;
        final pockets = ((data['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final pending = Map<String, dynamic>.from((data['pending'] as Map?) ?? {});
        final active = data['wallet']?['agentActive'] != false;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF065F46), Color(0xFF047857), Color(0xFF059669)],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(color: const Color(0xFF059669).withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.local_atm_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'جليبة الوكيل — أمانة الوكلاء 2106',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: Colors.white),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      active ? 'مفعّلة' : 'موقوفة',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: active ? const Color(0xFF065F46) : const Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: pockets
                    .map((p) => Expanded(
                          child: _PocketTile(
                            currency: (p['currency'] ?? '').toString(),
                            balance: (p['cashBalance'] ?? '0').toString(),
                          ),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _PendingChip(label: 'تغذية', count: pending['fund'] ?? 0),
                  const SizedBox(width: 8),
                  _PendingChip(label: 'استرداد', count: pending['refund'] ?? 0),
                  const SizedBox(width: 8),
                  _PendingChip(label: 'تسويات', count: pending['settle'] ?? 0),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PocketTile extends StatelessWidget {
  final String currency;
  final String balance;
  const _PocketTile({required this.currency, required this.balance});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(
            currency.isEmpty ? '—' : Currencies.symbols[currency] ?? currency,
            style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800, fontFamily: 'A2Z'),
          ),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              ServerAmt.fmt(balance),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, fontFamily: 'A2Z'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingChip extends StatelessWidget {
  final String label;
  final Object? count;
  const _PendingChip({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final c = int.tryParse('$count') ?? 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c > 0 ? const Color(0xFFFBBF24) : Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        '$label: $c',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          fontFamily: 'A2Z',
          color: c > 0 ? const Color(0xFF78350F) : Colors.white.withValues(alpha: 0.9),
        ),
      ),
    );
  }
}

// ============================================================
// بطاقة طلب مع أزرار الاعتماد/الرفض
// ============================================================
class _RequestCard extends StatefulWidget {
  final Map<String, dynamic> request;
  const _RequestCard({required this.request});

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool _busy = false;

  String _statusLabel(String s) {
    switch (s) {
      case 'PENDING':
        return 'بانتظار الموافقة';
      case 'APPROVED':
        return 'نُفذت';
      case 'REJECTED':
        return 'مرفوضة';
      case 'CANCELLED':
        return 'ألغاها المستخدم';
      default:
        return s;
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'PENDING':
        return const Color(0xFFB45309);
      case 'APPROVED':
        return const Color(0xFF047857);
      case 'REJECTED':
        return const Color(0xFFB91C1C);
      case 'CANCELLED':
        return const Color(0xFF64748B);
      default:
        return const Color(0xFF475569);
    }
  }

  Future<void> _decide(bool approve) async {
    final app = context.read<AppState>();
    String? note;
    if (!approve) {
      note = await _askNote();
      if (note == null) return;
    } else {
      final okGo = await confirmMoney(
        context,
        title: widget.request['type'] == 'FUND' ? 'اعتماد طلب التغذية' : 'اعتماد طلب الاسترداد',
        amountLine: widget.request['type'] == 'FUND'
            ? 'سيُخصم ${ServerAmt.fmt('${widget.request['amount']}')} ${widget.request['currency']} من جليبتك ويُضاف لجيب ${widget.request['customer']?['fullName'] ?? 'المستخدم'}'
            : 'سيُخصم ${ServerAmt.fmt('${widget.request['amount']}')} ${widget.request['currency']} من جيب ${widget.request['customer']?['fullName'] ?? 'المستخدم'} وتصرفه نقداً',
        confirmLabel: 'اعتماد وتنفيذ',
      );
      if (!okGo) return;
    }
    setState(() => _busy = true);
    final r = approve
        ? await app.agentApprove('${widget.request['id']}', note: note)
        : await app.agentReject('${widget.request['id']}', note: note);
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
  }

  Future<String?> _askNote() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سبب الرفض (اختياري)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15)),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          decoration: const InputDecoration(hintText: 'مثال: الجليبة غير كافية حالياً — جرب لاحقاً'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            child: const Text('رفض الطلب'),
          ),
        ],
      ),
    );
    return res;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final isFund = r['type'] == 'FUND';
    final status = (r['status'] ?? '').toString();
    final customer = Map<String, dynamic>.from((r['customer'] as Map?) ?? {});
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isFund ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: isFund ? const Color(0xFF059669) : const Color(0xFFB45309),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isFund ? 'طلب تغذية — ${customer['fullName'] ?? ''}' : 'طلب استرداد نقدي — ${customer['fullName'] ?? ''}',
                      style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.ink),
                    ),
                    Text(
                      '${r['requestNumber'] ?? ''} • ${customer['phone'] ?? ''}',
                      style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${ServerAmt.fmt('${r['amount']}')} ${r['currency']}',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: isFund ? const Color(0xFF059669) : const Color(0xFFB45309),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: _statusColor(status).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      _statusLabel(status),
                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: _statusColor(status)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(_methodIcon('${r['method']}'), size: 14, color: A2Z.ink3),
              const SizedBox(width: 4),
              Text(
                'طريقة التسليم: ${_methodLabel('${r['method']}')}',
                style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if ((r['customerNote'] ?? '').toString().isNotEmpty)
                Flexible(
                  child: Text(
                    '${r['customerNote']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3, fontStyle: FontStyle.italic),
                  ),
                ),
            ],
          ),
          if ((r['entryNumber'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'قيد: ${r['entryNumber']}',
              style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF047857), fontWeight: FontWeight.w900),
            ),
          ],
          if (status == 'PENDING') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _decide(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB91C1C),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 17),
                    label: const Text('رفض', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _decide(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_rounded, size: 17),
                    label: const Text('اعتماد وتنفيذ', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  IconData _methodIcon(String m) {
    switch (m) {
      case 'BANK':
        return Icons.account_balance_rounded;
      case 'EWALLET':
        return Icons.smartphone_rounded;
      default:
        return Icons.payments_rounded;
    }
  }

  String _methodLabel(String m) {
    switch (m) {
      case 'BANK':
        return 'تحويل بنكي';
      case 'EWALLET':
        return 'محفظة إلكترونية';
      default:
        return 'نقداً بيد اليد';
    }
  }
}

// ============================================================
// تبويب العمليات المباشرة بالهاتف: تغذية / استرداد (مبدّل)
// ============================================================
class _DirectOpsTab extends StatefulWidget {
  final String mode;
  const _DirectOpsTab({required this.mode});

  @override
  State<_DirectOpsTab> createState() => _DirectOpsTabState();
}

class _DirectOpsTabState extends State<_DirectOpsTab> {
  late String _mode = widget.mode;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        _WalletCard(),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ModeToggle(
                label: 'تغذية عميل',
                icon: Icons.south_west_rounded,
                active: _mode == 'FUND',
                onTap: () => setState(() => _mode = 'FUND'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ModeToggle(
                label: 'استرداد نقدي',
                icon: Icons.north_east_rounded,
                active: _mode == 'REFUND',
                onTap: () => setState(() => _mode = 'REFUND'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _DirectOpCard(mode: _mode),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _ModeToggle({required this.label, required this.icon, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF047857) : Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: active ? const Color(0xFF047857) : const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: active ? Colors.white : A2Z.ink3),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: active ? Colors.white : A2Z.ink3),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectOpCard extends StatefulWidget {
  final String mode;
  const _DirectOpCard({required this.mode});

  @override
  State<_DirectOpCard> createState() => _DirectOpCardState();
}

class _DirectOpCardState extends State<_DirectOpCard> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _currency = 'YER';
  bool _busy = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    if (phone.length < 4) {
      toast(context, 'أدخل رقم هاتف صحيحاً للمستخدم', error: true);
      return;
    }
    final amt = double.tryParse(amount);
    if (amt == null || amt <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً أكبر من صفر', error: true);
      return;
    }
    final app = context.read<AppState>();
    setState(() => _busy = true);
    final r = widget.mode == 'FUND'
        ? await app.agentFeedUser(phone: phone, currency: _currency, amount: amount, note: _noteCtrl.text.trim())
        : await app.agentRefundUser(phone: phone, currency: _currency, amount: amount, note: _noteCtrl.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
    if (r.ok) {
      _amountCtrl.clear();
      _noteCtrl.clear();
      _phoneCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFund = widget.mode == 'FUND';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isFund ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: isFund ? const Color(0xFF059669) : const Color(0xFFB45309),
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isFund ? 'تغذية مباشرة لعميل برقم هاتفه' : 'استرداد نقدي مباشر لعميل',
                  style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isFund
                ? 'تأكد أن العميل سلمك المبلغ نقدياً أو بنكياً أو عبر محفظته الإلكترونية قبل التنفيذ'
                : 'سلم العميل المبلغ نقداً بيد اليد ثم نفّذ — يخصم من جيبه ويرتفع لجليبتك',
            style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3, height: 1.5),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم هاتف العميل',
              prefixIcon: const Icon(Icons.phone_rounded, color: Color(0xFF059669), size: 20),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _currency,
            decoration: InputDecoration(
              labelText: 'العملة',
              prefixIcon: const Icon(Icons.currency_exchange_rounded, color: Color(0xFF059669), size: 20),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
            items: ['YER', 'SAR', 'USD', 'AED', 'EGP']
                .map((c) => DropdownMenuItem(value: c, child: Text('${Currencies.names[c]} (${c})', style: const TextStyle(fontFamily: 'A2Z', fontSize: 13))))
                .toList(),
            onChanged: (v) => setState(() => _currency = v ?? 'YER'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'المبلغ',
              prefixIcon: const Icon(Icons.payments_rounded, color: Color(0xFF059669), size: 20),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'ملاحظة (اختياري)',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: isFund ? const Color(0xFF059669) : const Color(0xFFB45309),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(isFund ? Icons.bolt_rounded : Icons.local_shipping_rounded, size: 19),
              label: Text(
                isFund ? 'تنفيذ التغذية الآن' : 'صرف الاسترداد الآن',
                style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب التسويات مع الإدارة
// ============================================================
class _SettlementsTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          _WalletCard(),
          const SizedBox(height: 12),
          const _SettleRequestCard(),
          const SizedBox(height: 14),
          const Text(
            'سجل التسويات',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.ink),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: app.fetchAgentSettlements(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(color: Color(0xFF059669))));
              }
              final list = snap.data ?? [];
              if (list.isEmpty) return const _EmptyCard(message: 'لا تسويات بعد — سجّل أول تسوية مع الإدارة');
              return Column(
                children: list.map((s) {
                  final dir = s['direction'] == 'IN';
                  final status = (s['status'] ?? '').toString();
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Icon(dir ? Icons.upload_rounded : Icons.download_rounded, color: dir ? const Color(0xFF059669) : const Color(0xFFB45309), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dir ? 'تسليم سيولة للإدارة (رفع الجليبة)' : 'طلب صرف سيولة من الإدارة',
                                style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.ink),
                              ),
                              Text(
                                '${s['createdAt'] ?? ''.toString().split('T').first} ${s['entryNumber'] != null ? '• قيد ${s['entryNumber']}' : ''}',
                                style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${ServerAmt.fmt('${s['amount']}')} ${s['currency']}',
                              style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.ink),
                            ),
                            Text(
                              status == 'PENDING' ? 'بانتظار الإدارة' : (status == 'APPROVED' ? 'نُفذت' : 'مرفوضة'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: status == 'PENDING'
                                    ? const Color(0xFFB45309)
                                    : (status == 'APPROVED' ? const Color(0xFF047857) : const Color(0xFFB91C1C)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SettleRequestCard extends StatefulWidget {
  const _SettleRequestCard();

  @override
  State<_SettleRequestCard> createState() => _SettleRequestCardState();
}

class _SettleRequestCardState extends State<_SettleRequestCard> {
  String _direction = 'IN';
  String _currency = 'YER';
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    final amt = double.tryParse(amount);
    if (amt == null || amt <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً', error: true);
      return;
    }
    final app = context.read<AppState>();
    setState(() => _busy = true);
    final r = await app.agentSettleRequest(direction: _direction, currency: _currency, amount: amount, note: _noteCtrl.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
    if (r.ok) _amountCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.sync_alt_rounded, color: Color(0xFF059669), size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تسوية مع الإدارة — حركة السيولة الفعلية',
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'IN: سلّمت الإدارة نقوداً محصّلة → ترتفع جليبتك • OUT: طلبت صرف سيولة لك → تنخفض الجليبة بعد صرفها',
            style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3, height: 1.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SettleDirChip(
                  label: 'سلّمت الإدارة (رفع)',
                  active: _direction == 'IN',
                  onTap: () => setState(() => _direction = 'IN'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SettleDirChip(
                  label: 'طلبت صرفاً (خفض)',
                  active: _direction == 'OUT',
                  onTap: () => setState(() => _direction = 'OUT'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _currency,
                  decoration: InputDecoration(
                    labelText: 'العملة',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  items: ['YER', 'SAR', 'USD', 'AED', 'EGP']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800))))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'المبلغ',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'ملاحظة للإدارة (اختياري)',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF047857),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded, size: 18),
              label: const Text('إرسال طلب التسوية للإدارة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettleDirChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _SettleDirChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF047857) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? const Color(0xFF047857) : const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: active ? Colors.white : A2Z.ink3,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// تبويب السجل: قيود محفظة الوكيل
// ============================================================
class _HistoryTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: app.fetchAgentHistory(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFF059669)));
          }
          final list = snap.data ?? [];
          if (list.isEmpty) {
            return ListView(children: const [_EmptyCard(message: 'لا قيود بعد — أول تغذية أو تسوية تظهر هنا')]);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: list.map((e) {
              final op = (e['operationType'] ?? '').toString();
              final isFund = op == 'AGENT_FUND_USER';
              final isSettleIn = op == 'AGENT_SETTLE_IN';
              final isSettleOut = op == 'AGENT_SETTLE_OUT';
              final label = Ops.labels[op] ?? op;
              final icon = isFund
                  ? Icons.south_west_rounded
                  : isSettleIn
                      ? Icons.upload_rounded
                      : isSettleOut
                          ? Icons.download_rounded
                          : Icons.north_east_rounded;
              final color = isFund || isSettleIn ? const Color(0xFF059669) : const Color(0xFFB45309);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.ink)),
                          Text(
                            '${e['entryNumber'] ?? ''} • ${e['description'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${ServerAmt.fmt('${e['amountTo']}')} ${e['currencyTo'] ?? ''}',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: color),
                    ),
                  ],
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

// ============================================================
// عناصر مشتركة صغيرة
// ============================================================
class _FilterChips extends StatelessWidget {
  final String active;
  final ValueChanged<String> onTap;
  const _FilterChips({required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final items = [
      ('PENDING', 'المعلقة'),
      ('APPROVED', 'المنفذة'),
      ('REJECTED', 'المرفوضة'),
      ('ALL', 'الكل'),
    ];
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: items
          .map((it) => GestureDetector(
                onTap: () => onTap(it.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(
                    color: active == it.$1 ? const Color(0xFF059669) : Colors.white,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: active == it.$1 ? const Color(0xFF059669) : const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    it.$2,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: active == it.$1 ? Colors.white : A2Z.ink3,
                    ),
                  ),
                ),
              ))
          .toList(),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String message;
  const _EmptyCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const Icon(Icons.inbox_rounded, size: 34, color: Color(0xFF94A3B8)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.ink3, height: 1.6, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Color(0xFFC2410C), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF9A3412), height: 1.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
