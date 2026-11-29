// ============================================================
// A2Z HORIZON — نوافذ خدمات الوكيل للمستخدم (REQ العميل 28/11)
// تغذية عبر وكيل: سلّمت الوكيل نقدياً/بنكياً/إلكترونياً وهو يغذي حسابك
// استرداد نقدي من وكيل: تحوّل بقايا رصيدك نقداً من أي وكيل
// + متابعة طلباتي لدى الوكلاء مع الإلغاء قبل الاعتماد
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

// ============================================================
// ورقة: طلب تغذية عبر وكيل
// ============================================================
void showAgentFundRequestSheet(BuildContext context) {
  _showAgentRequestSheet(context, isFund: true);
}

// ============================================================
// ورقة: طلب استرداد نقدي من وكيل
// ============================================================
void showAgentRefundRequestSheet(BuildContext context) {
  _showAgentRequestSheet(context, isFund: false);
}

void _showAgentRequestSheet(BuildContext context, {required bool isFund}) {
  final agentsFuture = context.read<AppState>().fetchAgents();
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AgentRequestSheet(future: agentsFuture, isFund: isFund),
  );
}

class _AgentRequestSheet extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> future;
  final bool isFund;
  const _AgentRequestSheet({required this.future, required this.isFund});

  @override
  State<_AgentRequestSheet> createState() => _AgentRequestSheetState();
}

class _AgentRequestSheetState extends State<_AgentRequestSheet> {
  Map<String, dynamic>? _agent;
  String _currency = 'YER';
  String _method = 'CASH';
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  // نسخة قابلة لإعادة المحاولة من future الوكلاء (يسمح بزر «إعادة المحاولة»)
  late Future<List<Map<String, dynamic>>> _agentsFuture;

  @override
  void initState() {
    super.initState();
    _agentsFuture = widget.future;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _retryAgents() {
    setState(() {
      _agentsFuture = context.read<AppState>().fetchAgents();
    });
  }

  Future<void> _submit() async {
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    final amt = double.tryParse(amount);
    if (_agent == null) {
      setState(() => _error = 'اختر الوكيل أولاً');
      return;
    }
    if (amt == null || amt <= 0) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً أكبر من صفر');
      return;
    }
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = widget.isFund
        ? await app.requestAgentFund(
            agentWalletId: '${_agent!['walletId']}',
            currency: _currency,
            amount: amount,
            method: _method,
            note: _noteCtrl.text.trim(),
          )
        : await app.requestAgentRefund(
            agentWalletId: '${_agent!['walletId']}',
            currency: _currency,
            amount: amount,
            method: _method,
            note: _noteCtrl.text.trim(),
          );
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      Navigator.pop(context);
      toast(context, r.message);
    } else {
      setState(() => _error = r.message);
    }
  }

  @override
  Widget build(BuildContext context) {

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 18,
        left: 18,
        right: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _agentsFuture,
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: LoadingView(label: 'جارٍ جلب الوكلاء…'),
            );
          }
          if (snap.hasError) {
            return SizedBox(
              height: 300,
              child: ErrorRetryCard(
                label: 'تعذر جلب قائمة الوكلاء — تحقق من الاتصال',
                onRetry: _retryAgents,
              ),
            );
          }
          final list = snap.data ?? [];
          if (_agent == null && list.isNotEmpty) {
            _agent = list.first;
            final curs = ((_agent!['currencies'] as List?) ?? []).map((e) => e.toString()).toList();
            if (curs.isNotEmpty && !curs.contains(_currency)) _currency = curs.first;
          }
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: widget.isFund ? const Color(0xFFECFDF5) : const Color(0xFFFFF7ED),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: widget.isFund ? const Color(0xFFA7F3D0) : const Color(0xFFFED7AA)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
                        color: widget.isFund ? const Color(0xFF059669) : const Color(0xFFC2410C),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isFund ? 'تغذية الحساب عبر وكيل' : 'استرداد نقدي من وكيل',
                            style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0A1F44)),
                          ),
                          Text(
                            widget.isFund
                                ? 'سلّمت الوكيل المبلغ نقدياً أو بنكياً أو عبر محفظته — يعتمد الطلب فيُقيد في جيبك فوراً'
                                : 'حوّل بقايا رصيدك نقداً — الوكيل يصرف لك المبلغ بيد اليد ويُخصم من جيبك',
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.45),
                          ),
                        ],
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                  ],
                ),
                const Divider(height: 22),
                if (snap.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    child: Column(
                      children: [
                        const Icon(Icons.store_mall_directory_outlined, size: 40, color: Color(0xFF94A3B8)),
                        const SizedBox(height: 10),
                        Text(
                          'لا يوجد وكلاء مفعّلون حالياً — تواصل مع الإدارة',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text('اختر الوكيل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                  const SizedBox(height: 8),
                  ...list.map((a) {
                    final selected = _agent != null && '${_agent!['walletId']}' == '${a['walletId']}';
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _agent = a;
                          final curs = ((a['currencies'] as List?) ?? []).map((e) => e.toString()).toList();
                          if (curs.isNotEmpty && !curs.contains(_currency)) _currency = curs.first;
                        });
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: selected ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: selected ? const Color(0xFF059669) : const Color(0xFFE2E8F0), width: selected ? 1.6 : 1),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected ? Icons.check_circle_rounded : Icons.storefront_rounded,
                              color: selected ? const Color(0xFF059669) : const Color(0xFF64748B),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${a['fullName']}', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                                  Text('${a['phone']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
                                ],
                              ),
                            ),
                            Wrap(
                              spacing: 4,
                              children: (((a['currencies'] as List?) ?? []))
                                  .map((c) => Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFE2E8F0))),
                                        child: Text('$c', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _currency,
                          isDense: true,
                          decoration: const InputDecoration(labelText: 'العملة', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                          items: ['YER', 'SAR', 'USD', 'AED', 'EGP']
                              .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 13))))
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
                          decoration: const InputDecoration(labelText: 'المبلغ', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      _MethodChip(label: 'نقداً بيد اليد', icon: Icons.payments_rounded, active: _method == 'CASH', onTap: () => setState(() => _method = 'CASH')),
                      _MethodChip(label: 'تحويل بنكي', icon: Icons.account_balance_rounded, active: _method == 'BANK', onTap: () => setState(() => _method = 'BANK')),
                      _MethodChip(label: 'محفظة إلكترونية', icon: Icons.smartphone_rounded, active: _method == 'EWALLET', onTap: () => setState(() => _method = 'EWALLET')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة للوكيل (اختياري)',
                      filled: true,
                      fillColor: Color(0xFFF8FAFC),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFFCDD2))),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFC62828)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_error!, style: const TextStyle(color: Color(0xFFC62828), fontSize: 11.5, fontWeight: FontWeight.w700))),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.isFund ? const Color(0xFF059669) : const Color(0xFFC2410C),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(
                            widget.isFund ? 'إرسال طلب التغذية للوكيل' : 'إرسال طلب الاسترداد للوكيل',
                            style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5),
                          ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MethodChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _MethodChip({required this.label, required this.icon, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF047857) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: active ? const Color(0xFF047857) : const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? Colors.white : A2Z.ink3Of(context)),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w900, color: active ? Colors.white : A2Z.ink3Of(context))),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// صفحة: طلباتي لدى الوكلاء (متابعة + إلغاء المعلق)
// ============================================================
class MyAgentRequestsPage extends StatelessWidget {
  const MyAgentRequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'طلباتي لدى الوكلاء'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: app.fetchAgentRequests(mine: true),
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final list = snap.data ?? [];
            if (list.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Column(
                      children: [
                        const Icon(Icons.store_mall_directory_outlined, size: 44, color: Color(0xFF94A3B8)),
                        const SizedBox(height: 12),
                        Text(
                          'لا توجد طلبات بعد',
                          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'اطلب التغذية عبر وكيل بعد تسليمه المبلغ نقدياً أو بنكياً،\nأو اطلب استرداد بقايا رصيدك نقداً من أي وكيل.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.ink3Of(context), height: 1.6),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: list.map((r) {
                final type = r['type'] == 'FUND';
                final status = (r['status'] ?? '').toString();
                final (statusLabel, statusColor) = switch (status) {
                  'PENDING' => ('بانتظار موافقة الوكيل', const Color(0xFFB45309)),
                  'APPROVED' => ('نُفذ — قيد ${r['entryNumber'] ?? ''}', const Color(0xFF047857)),
                  'REJECTED' => ('مرفوض${(r['agentNote'] ?? '').toString().isNotEmpty ? ': ${r['agentNote']}' : ''}', const Color(0xFFB91C1C)),
                  'CANCELLED' => ('ألغيته', const Color(0xFF64748B)),
                  _ => (status, const Color(0xFF475569)),
                };
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            type ? Icons.south_west_rounded : Icons.north_east_rounded,
                            color: type ? const Color(0xFF059669) : const Color(0xFFB45309),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              type ? 'تغذية عبر وكيل' : 'استرداد نقدي',
                              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
                            ),
                          ),
                          Text(
                            '${r['amount']} ${r['currency']}',
                            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: type ? const Color(0xFF059669) : const Color(0xFFB45309)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('الوكيل: ${r['agentName']} • ${r['agentPhone']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.ink3Of(context))),
                      Text('طلب ${r['requestNumber']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context))),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                            child: Text(
                              statusLabel,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: statusColor),
                            ),
                          ),
                          const Spacer(),
                          if (status == 'PENDING')
                            TextButton.icon(
                              onPressed: () async {
                                final okGo = await confirmMoney(
                                  context,
                                  title: 'إلغاء الطلب',
                                  amountLine: 'سيُلغي طلب ${r['requestNumber']} قبل اعتماد الوكيل',
                                  confirmLabel: 'إلغاء الطلب',
                                  danger: true,
                                );
                                if (!okGo || !context.mounted) return;
                                final rr = await context.read<AppState>().cancelAgentRequest('${r['id']}');
                                if (context.mounted) toast(context, rr.message, error: !rr.ok);
                              },
                              style: TextButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
                              icon: const Icon(Icons.close_rounded, size: 15),
                              label: const Text('إلغاء الطلب', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12)),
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
      ),
    );
  }
}
