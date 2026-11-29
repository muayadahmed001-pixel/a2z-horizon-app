// ============================================================
// A2Z HORIZON — إدارة وكلاء التغذية (REQ العميل 28/11)
// الإدارة تنشئ الوكلاء وتوقفهم وتفعّلهم وتموّل الجليبة وتعتمد التسويات
// ويُراقب طلبات التغذية والاسترداد في كل المنصة
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';

class AdminAgentsView extends StatefulWidget {
  const AdminAgentsView({super.key});

  @override
  State<AdminAgentsView> createState() => _AdminAgentsViewState();
}

class _AdminAgentsViewState extends State<AdminAgentsView> {
  Future<void> _reload() async {
    context.read<AppState>().bump();
    await Future.delayed(const Duration(milliseconds: 400));
    if (mounted) setState(() {});
  }

  Future<void> _createAgent() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String country = 'YE';
    bool promote = false;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('إضافة وكيل تغذية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('حساب بدور AGENT مع محفظة وكيل بثلاثة جيوب بجانب محفظته الشخصية', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم الكامل', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'رقم الهاتف (دخول الوكيل)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'كلمة المرور (8 أحرف على الأقل)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: country,
                  decoration: const InputDecoration(labelText: 'الدولة (تحدد عملات الجيوب)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'YE', child: Text('اليمن (YER)', style: TextStyle(fontFamily: 'A2Z'))),
                    DropdownMenuItem(value: 'SA', child: Text('السعودية (SAR)', style: TextStyle(fontFamily: 'A2Z'))),
                    DropdownMenuItem(value: 'AE', child: Text('الإمارات (AED)', style: TextStyle(fontFamily: 'A2Z'))),
                    DropdownMenuItem(value: 'EG', child: Text('مصر (EGP)', style: TextStyle(fontFamily: 'A2Z'))),
                    DropdownMenuItem(value: 'US', child: Text('أمريكا (USD)', style: TextStyle(fontFamily: 'A2Z'))),
                  ],
                  onChanged: (v) => setS(() => country = v ?? 'YE'),
                ),
                CheckboxListTile(
                  value: promote,
                  onChanged: (v) => setS(() => promote = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('ترقية حساب قائم بهذا الرقم', style: TextStyle(fontFamily: 'A2Z', fontSize: 13, fontWeight: FontWeight.w800)),
                  subtitle: const Text('يحوّل مستخدماً موجوداً إلى دور وكيل ويضيف محفظة الوكيل', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5)),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().length < 4 || passCtrl.text.length < 8) {
                      toast(ctx, 'أكمل البيانات — كلمة المرور 8 أحرف على الأقل', error: true);
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF047857),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  icon: const Icon(Icons.person_add_alt_rounded, size: 19),
                  label: const Text('إنشاء الوكيل ومحفظته', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (created != true || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.adminCreateAgent(
      fullName: nameCtrl.text.trim(),
      phone: phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), ''),
      password: passCtrl.text,
      countryCode: country,
      promoteExisting: promote,
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) _reload();
  }

  Future<void> _fundAgent(Map<String, dynamic> agent) async {
    final amountCtrl = TextEditingController();
    String currency = 'YER';
    final pockets = ((agent['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (pockets.isNotEmpty) currency = '${pockets.first['currency'] ?? 'YER'}';

    final go = await showModalBottomSheet<bool>(
      context: context,
      // v15.4.2: عقد الورقة الموحد — النموذج يُمرر ويتفاعل مع الكيبورد ولا يُقص
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => A2ZSheetBody(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('تمويل جليبة الوكيل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text(
                  'تنفذها بعد استلامك مبلغ الوكيل نقدياً أو تحويله بنكياً — قيد مزدوج: بنك الأمانة / أمانة الوكلاء',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: currency,
                        decoration: const InputDecoration(labelText: 'العملة', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                        items: pockets
                            .where((p) => (p['currency'] ?? '').toString().isNotEmpty)
                            .map((p) => DropdownMenuItem(value: '${p['currency']}', child: Text('${p['currency']}', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900))))
                            .toList(),
                        onChanged: (v) => setS(() => currency = v ?? currency),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'المبلغ', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () {
                    final amt = double.tryParse(amountCtrl.text.trim().replaceAll(',', ''));
                    if (amt == null || amt <= 0) {
                      toast(ctx, 'أدخل مبلغاً صحيحاً', error: true);
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF047857),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  child: const Text('تنفيذ التمويل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
                ),
              ],
            ),
          ),
      ),
    );

    if (go != true || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.adminFundAgent(
      agentWalletId: '${agent['walletId']}',
      currency: currency,
      amount: amountCtrl.text.trim().replaceAll(',', ''),
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) _reload();
  }

  Future<void> _resolveSettlement(Map<String, dynamic> s, bool approve) async {
    final app = context.read<AppState>();
    final okGo = await confirmMoney(
      context,
      title: approve ? 'اعتماد طلب التسوية' : 'رفض طلب التسوية',
      amountLine: approve
          ? (s['direction'] == 'IN'
              ? 'سيرتفع جيب الوكيل ${ServerAmt.fmt('${s['amount']}')} ${s['currency']} بعد تسليمه المبلغ فعلياً'
              : 'سيصرف للوكيل ${ServerAmt.fmt('${s['amount']}')} ${s['currency']} من بنك الأمانة')
          : 'سيُرفض الطلب ويُبلغ الوكيل',
      confirmLabel: approve ? 'اعتماد وتنفيذ' : 'رفض',
      danger: !approve,
    );
    if (!okGo || !mounted) return;
    final r = await app.adminResolveAgentSettlement('${s['id']}', approve);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // ===== الوكلاء =====
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('وكلاء التغذية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context))),
                    Text('محافظ الجليبة • التفعيل • التمويل', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _createAgent,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF047857),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.person_add_alt_rounded, size: 17),
                label: const Text('وكيل جديد', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: app.adminFetchAgents(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
              }
              final agents = snap.data ?? [];
              if (agents.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Text('لا وكلاء بعد — أضف أول وكيل تغذية', style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                );
              }
              return Column(
                children: agents.map((a) {
                  final active = a['agentActive'] == true;
                  final pockets = ((a['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(Icons.local_atm_rounded, color: Color(0xFF059669), size: 20),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${a['fullName']}', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                                  Text('${a['phone']} • ${a['countryCode']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
                                ],
                              ),
                            ),
                            Switch(
                              value: active,
                              activeThumbColor: const Color(0xFF059669),
                              onChanged: (v) async {
                                final r = await app.adminToggleAgent('${a['id']}', v);
                                if (context.mounted) toast(context, r.message, error: !r.ok);
                                if (r.ok) _reload();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: pockets
                              .map((p) => Expanded(
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 3),
                                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                      ),
                                      child: Column(
                                        children: [
                                          Text('${p['currency']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
                                          FittedBox(
                                            child: Text(
                                              ServerAmt.fmt('${p['cashBalance']}'),
                                              style: const TextStyle(fontFamily: 'A2Z', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 10),
                        if ((a['walletId'] ?? '').toString().isNotEmpty)
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => _fundAgent(a),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF047857),
                                side: const BorderSide(color: Color(0xFFA7F3D0)),
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.add_card_rounded, size: 17),
                              label: const Text('تمويل الجليبة (تسوية نقدية حقيقية)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5)),
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 18),

          // ===== التسويات المعلقة =====
          Text('طلبات التسويات المعلقة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
          Text('تسليم الوكيل سيولة محصّلة أو طلبه صرف سيولة', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
          const SizedBox(height: 8),
          FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
            future: app.adminFetchAgentRequests(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator()));
              }
              final settlements = (snap.data?['settlements'] ?? []).where((s) => s['status'] == 'PENDING').toList();
              if (settlements.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Text('لا تسويات معلقة', style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                );
              }
              return Column(
                children: settlements.map((s) {
                  final agentInfo = Map<String, dynamic>.from(((s['agentWallet'] as Map?)?['user'] as Map?) ?? {});
                  final isIn = s['direction'] == 'IN';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isIn ? const Color(0xFFA7F3D0) : const Color(0xFFFED7AA)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(isIn ? Icons.upload_rounded : Icons.download_rounded, color: isIn ? const Color(0xFF059669) : const Color(0xFFB45309), size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isIn ? 'تسليم سيولة — ${agentInfo['fullName'] ?? ''}' : 'طلب صرف سيولة — ${agentInfo['fullName'] ?? ''}',
                                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)),
                              ),
                            ),
                            Text(
                              '${ServerAmt.fmt('${s['amount']}')} ${s['currency']}',
                              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: isIn ? const Color(0xFF059669) : const Color(0xFFB45309)),
                            ),
                          ],
                        ),
                        if ((s['note'] ?? '').toString().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('ملاحظة: ${s['note']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context), fontStyle: FontStyle.italic)),
                          ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _resolveSettlement(s, false),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFB91C1C),
                                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                                ),
                                icon: const Icon(Icons.close_rounded, size: 15),
                                label: const Text('رفض', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _resolveSettlement(s, true),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF047857),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                                ),
                                icon: const Icon(Icons.check_rounded, size: 15),
                                label: const Text('اعتماد وتنفيذ', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12)),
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
          const SizedBox(height: 18),

          // ===== مراقبة طلبات التغذية/الاسترداد =====
          Text('آخر طلبات التغذية والاسترداد', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
          Text('مراقبة شاملة — كل طلبات الوكلاء في المنصة', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
          const SizedBox(height: 8),
          FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
            future: app.adminFetchAgentRequests(),
            builder: (ctx, snap) {
              final requests = (snap.data?['requests'] ?? []).take(30).toList();
              if (requests.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Text('لا طلبات بعد', style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                );
              }
              return Column(
                children: requests.map((r) {
                  final isFund = r['type'] == 'FUND';
                  final status = (r['status'] ?? '').toString();
                  final cust = Map<String, dynamic>.from((r['customer'] as Map?) ?? {});
                  final agentU = Map<String, dynamic>.from(((r['agentWallet'] as Map?)?['user'] as Map?) ?? {});
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Row(
                      children: [
                        Icon(isFund ? Icons.south_west_rounded : Icons.north_east_rounded, color: isFund ? const Color(0xFF059669) : const Color(0xFFB45309), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${cust['fullName'] ?? ''} ← ${agentU['fullName'] ?? ''}',
                                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${r['requestNumber']} • ${isFund ? 'تغذية' : 'استرداد'} • $status',
                                style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${ServerAmt.fmt('${r['amount']}')} ${r['currency']}',
                          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context)),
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
