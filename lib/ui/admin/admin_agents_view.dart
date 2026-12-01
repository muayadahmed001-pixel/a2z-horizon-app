// ============================================================
// A2Z HORIZON — إدارة وكلاء التغذية — حوكمة v16
// الإدارة هي المصدر الوحيد للجليبة: تمويل + خصم إداري (مرآة التمويل)
// + ضوابط لكل وكيل (سقوف وصلاحيات مفروضة في محرك الخادم)
// + سجل كامل بأرقام القيود + أمانة الوكلاء + إشعارات فورية للوكيل
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/fee_summary.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';

/// حالة طلب الوكيل بالعربية — الرمز الخام (PENDING/APPROVED…) لا يظهر للمدير
const Map<String, String> _requestStatusLabels = {
  'PENDING': 'معلق',
  'APPROVED': 'منفذ',
  'REJECTED': 'مرفوض',
  'CANCELLED': 'ألغاه المستخدم',
};

/// تسمية عربية لعمليات قيود جليبة الوكيل عندما لا يرسل الخادم operationLabel
const Map<String, String> _agentOpLabels = {
  'AGENT_FUND_USER': 'تغذية عميل',
  'AGENT_REFUND_USER': 'استرداد نقدي لعميل',
  'AGENT_SETTLE_IN': 'تسليم سيولة للإدارة',
  'AGENT_SETTLE_OUT': 'صرف سيولة من الإدارة',
  'AGENT_TOPUP': 'تمويل جليبة من الإدارة',
  'AGENT_DEDUCT': 'خصم إداري من الإدارة',
  'AGENT_ADMIN_FUND': 'تمويل جليبة من الإدارة',
  'AGENT_ADMIN_DEDUCT': 'خصم إداري من الإدارة',
};

String _opLabel(Map<String, dynamic> e) {
  final t = (e['operationType'] ?? '').toString();
  final l = (e['operationLabel'] ?? '').toString();
  if (l.isNotEmpty) return l;
  return _agentOpLabels[t] ?? 'عملية على الجليبة';
}

/// قراءة رقم آمنة من حقول الخادم (int/double/String)
int _asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? double.tryParse('${v ?? ''}')?.toInt() ?? fallback;
}

/// قائمة خرائط آمنة من حقل خادم (null/غير قائمة → فارغة)
List<Map<String, dynamic>> _mapList(dynamic v) => ((v as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// نص آمن من حقل خادم
String _s(dynamic v) => (v ?? '').toString();

/// رقم عشري آمن من حقل خادم نصي (decimal strings)
double _num(dynamic v) => double.tryParse(_s(v).replaceAll(',', '')) ?? 0;

/// سقف ذاتي: 0 أو فارغ = بلا حد
String _limLabel(dynamic v) {
  final n = _num(v);
  return n <= 0 ? 'بلا حد' : ServerAmt.fmt(_s(v));
}

/// نسبة عمولة من نص عشري (1 / 2.5) — بلا أصفار زائدة
String _pctLabel(dynamic v, [String fallback = '1']) {
  final d = double.tryParse(_s(v));
  if (d == null || d < 0) return fallback;
  return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toString();
}

/// رسالة ودّية: أكواد الخادم الخامة (AGENT_* / INSUFFICIENT_*) لا تظهر للمدير
String _friendly(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}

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
      // theme-aware: كانت خلفية بيضاء صلبة تُختفي نصوصها في الوضع الليلي
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('إنشاء وكيل تغذية جديد', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(ctx)), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('حساب جديد أو ترقية مستخدم قائم — تُنشأ محفظة وكيل بثلاثة جيوب', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم الكامل', filled: true, border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'الهاتف (بصيغة دولية بدون +)', filled: true, border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: passCtrl, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'كلمة المرور', filled: true, border: OutlineInputBorder())),
              const SizedBox(height: 10),
              // v16.4.7 إصلاح كارثي: قائمة «الدولة» كانت داخل Row بلا Expanded
              // فتأكد العرض إلى عمود ضيق جدًا فظهرت الأحرف عمودياً حرفاً-حرفاً
              // («ترقية حساب قائم» و«الدولة» فوق بعضها) — الآن كل عنصر له عرض
              // محدد: القائمة 3/5 والمفتاح 2/5 فيستقيم السطر كاملاً
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: country,
                      decoration: const InputDecoration(labelText: 'الدولة', filled: true, border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'YE', child: Text('اليمن YE')),
                        DropdownMenuItem(value: 'SA', child: Text('السعودية SA')),
                      ],
                      onChanged: (v) => setS(() => country = v ?? 'YE'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: promote,
                      activeThumbColor: const Color(0xFF047857),
                      title: Text('ترقية حساب قائم', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                      onChanged: (v) => setS(() => promote = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty || passCtrl.text.isEmpty) {
                    toast(ctx, 'أكمل الاسم والهاتف وكلمة المرور', error: true);
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF047857),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                child: const Text('إنشاء الوكيل', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ]),
          ),
        ),
      ),
    );

    if (created != true || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.adminCreateAgent(
      fullName: nameCtrl.text.trim(),
      phone: phoneCtrl.text.trim(),
      password: passCtrl.text,
      countryCode: country,
      promoteExisting: promote,
    );
    if (!mounted) return;
    toast(context, _friendly(r.message, r.ok ? 'أُنشئ حساب الوكيل ومحفظته' : 'تعذر إنشاء الوكيل'), error: !r.ok);
    if (r.ok) _reload();
  }

  // ==================== تمويل جليبة (رفع) ====================
  Future<void> _fundAgent(Map<String, dynamic> agent) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String currency = 'YER';
    final pockets = ((agent['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (pockets.isNotEmpty) currency = '${pockets.first['currency'] ?? 'YER'}';

    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => A2ZSheetBody(
          title: 'تمويل جليبة الوكيل',
          subtitle: 'نفّذ بعد استلامك مبلغ الوكيل نقدياً أو تحويله بنكياً — قيد مزدوج: بنك الأمانة / أمانة الوكلاء',
          titleIcon: Icons.add_card_rounded,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: currency,
                      decoration: const InputDecoration(labelText: 'العملة', filled: true, border: OutlineInputBorder()),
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
                      decoration: const InputDecoration(labelText: 'المبلغ', filled: true, border: OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'ملاحظة (اختياري) — مرجع الإيصال أو طريقة الاستلام', filled: true, border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Text(
                'الوكيل سيستلم إشعاراً فورياً برقم القيد — والسقف الإداري للجليبة يُفرض من محرك الخادم',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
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
    // تمويل جليبة = حركة مالية فعلية من بنك الأمانة — تأكيد صريح بالمبلغ قبل التنفيذ
    final amt = amountCtrl.text.trim().replaceAll(',', '');
    final okGo = await confirmMoney(
      context,
      title: 'تأكيد تمويل جليبة ${agent['fullName']}',
      amountLine: 'سيُضاف ${ServerAmt.fmt(amt)} $currency إلى جليبة ${agent['fullName']} ويُخصم من بنك الأمانة — تأكد من استلام المبلغ فعلياً',
      confirmLabel: 'تمويل وتنفيذ',
    );
    if (!okGo || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.adminFundAgent(
      agentWalletId: '${agent['walletId']}',
      currency: currency,
      amount: amt,
      note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
    );
    if (!mounted) return;
    toast(context, _friendly(r.message, r.ok ? 'تم تمويل الجليبة' : 'تعذر تنفيذ التمويل'), error: !r.ok);
    if (r.ok) _reload();
  }

  // ==================== خصم إداري من الجليبة (مرآة التمويل — v16) ====================
  Future<void> _deductAgent(Map<String, dynamic> agent) async {
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String currency = 'YER';
    final pockets = ((agent['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (pockets.isNotEmpty) currency = '${pockets.first['currency'] ?? 'YER'}';

    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => A2ZSheetBody(
          title: 'خصم إداري من الجليبة',
          subtitle: 'العملة المرآة للتمويل — تصحيح أخطاء التمويل أو سحب الجليبة بنفس المحرك المحاسبي بالعكس',
          titleIcon: Icons.remove_circle_outline_rounded,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.destructiveOf(ctx).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.destructiveOf(ctx).withValues(alpha: 0.25)),
                ),
                child: Text(
                  'السبب إلزامي — يُقيد في سجل التدقيق ويُشعَر الوكيل فوراً. لا يمكن الخصم تحت الصفر.',
                  style: TextStyle(fontSize: 10.5, color: A2Z.destructiveOf(ctx), height: 1.4, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: currency,
                      decoration: const InputDecoration(labelText: 'العملة', filled: true, border: OutlineInputBorder()),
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
                      decoration: const InputDecoration(labelText: 'المبلغ المخصوم', filled: true, border: OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'سبب الخصم (إلزامي)', filled: true, border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  final amt = double.tryParse(amountCtrl.text.trim().replaceAll(',', ''));
                  if (amt == null || amt <= 0) {
                    toast(ctx, 'أدخل مبلغاً صحيحاً', error: true);
                    return;
                  }
                  if (reasonCtrl.text.trim().isEmpty) {
                    toast(ctx, 'سبب الخصم إلزامي — وثّق السبب', error: true);
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.destructiveOf(ctx),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
                label: const Text('تنفيذ الخصم الإداري', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    );

    if (go != true || !mounted) return;
    final okGo = await confirmMoney(
      context,
      title: 'تأكيد الخصم الإداري',
      amountLine: 'سيُخصم ${ServerAmt.fmt(amountCtrl.text.trim().replaceAll(',', ''))} $currency من جليبة ${agent['fullName']} — السبب: ${reasonCtrl.text.trim()}',
      confirmLabel: 'خصم وتنفيذ',
      danger: true,
    );
    if (!okGo || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.adminFundDeductAgent(
      agentWalletId: '${agent['walletId']}',
      currency: currency,
      amount: amountCtrl.text.trim().replaceAll(',', ''),
      note: reasonCtrl.text.trim(),
    );
    if (!mounted) return;
    toast(context, _friendly(r.message, r.ok ? 'نُفذ الخصم الإداري' : 'تعذر تنفيذ الخصم'), error: !r.ok);
    if (r.ok) _reload();
  }

  // ==================== ضوابط الوكيل (سقوف وصلاحيات — v16) ====================
  Future<void> _controlsAgent(Map<String, dynamic> agent) async {
    final app = context.read<AppState>();
    // الدالة تُرجع null عند فشل الجلب (لا استثناء) — نفتح الورقة بقيم فارغة (بلا حد)
    final saved = await app.adminFetchAgentControls('${agent['id']}');
    if (!mounted) return;

    final floatCapCtrl = TextEditingController(text: saved?['floatCap'] == null ? '' : '${saved!['floatCap']}');
    final maxFeedCtrl = TextEditingController(text: saved?['maxFeedPerTx'] == null ? '' : '${saved!['maxFeedPerTx']}');
    final dailyCtrl = TextEditingController(text: saved?['dailyFeedCap'] == null ? '' : '${saved!['dailyFeedCap']}');
    bool canFeed = saved?['canFeed'] != false;
    bool canRefund = saved?['canRefund'] != false;
    bool canSettle = saved?['canRequestSettle'] != false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: A2ZSheetBody(
            title: 'ضوابط جليبة — ${agent['fullName']}',
            subtitle: 'الفروض تُنفذ في محرك الخادم نفسه — الفارغ يعني بلا حد',
            titleIcon: Icons.tune_rounded,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (saved != null && (saved['updatedAt'] ?? '').toString().isNotEmpty) ...[
                  Builder(
                    builder: (bctx) {
                      final upd = '${saved['updatedAt']}';
                      final short = upd.length >= 16 ? upd.substring(0, 16).replaceAll('T', ' ') : upd;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('آخر تحديث للضوابط: $short', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(bctx))),
                      );
                    },
                  ),
                ],
                _ctrlField(floatCapCtrl, 'سقف الجليبة الأقصى لكل عملة'),
                const SizedBox(height: 10),
                _ctrlField(maxFeedCtrl, 'الحد الأقصى لعملية تغذية واحدة'),
                const SizedBox(height: 10),
                _ctrlField(dailyCtrl, 'السقف اليومي للتغذية لكل عملة'),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: canFeed,
                      activeThumbColor: const Color(0xFF047857),
                      title: Text('تغذية العملاء عبر الوكيل', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(ctx))),
                      subtitle: Text(canFeed ? 'مسموحة' : 'موقوفة — التطبيق سيرفض التغذية من الخادم', style: TextStyle(fontSize: 10, color: canFeed ? A2Z.okOf(ctx) : A2Z.destructiveOf(ctx))),
                      onChanged: (v) => setS(() => canFeed = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: canRefund,
                      activeThumbColor: const Color(0xFF047857),
                      title: Text('الاسترداد النقدي عبر الوكيل', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(ctx))),
                      subtitle: Text(canRefund ? 'مسموح' : 'موقوف — التطبيق سيرفض الاسترداد من الخادم', style: TextStyle(fontSize: 10, color: canRefund ? A2Z.okOf(ctx) : A2Z.destructiveOf(ctx))),
                      onChanged: (v) => setS(() => canRefund = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: canSettle,
                      activeThumbColor: const Color(0xFF047857),
                      title: Text('طلبات التسوية مع الإدارة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(ctx))),
                      subtitle: Text(canSettle ? 'مسموحة' : 'موقوفة — الوكيل لا يستطيع طلب تسويات', style: TextStyle(fontSize: 10, color: canSettle ? A2Z.okOf(ctx) : A2Z.destructiveOf(ctx))),
                      onChanged: (v) => setS(() => canSettle = v),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    // تحقق: الحقول الرقمية إما فارغة (بلا حد) أو أرقام موجبة
                    String? parseOpt(TextEditingController c) {
                      final raw = c.text.trim().replaceAll(',', '');
                      if (raw.isEmpty) return null;
                      final v = double.tryParse(raw);
                      return (v == null || v <= 0) ? null : raw;
                    }

                    final fc = parseOpt(floatCapCtrl);
                    final mf = parseOpt(maxFeedCtrl);
                    final dc = parseOpt(dailyCtrl);
                    final badCap = floatCapCtrl.text.trim().isNotEmpty && fc == null;
                    final badFeed = maxFeedCtrl.text.trim().isNotEmpty && mf == null;
                    final badDaily = dailyCtrl.text.trim().isNotEmpty && dc == null;
                    if (badCap || badFeed || badDaily) {
                      toast(ctx, 'السقوف يجب أن تكون أرقاماً موجبة أو فارغة (بلا حد)', error: true);
                      return;
                    }
                    Navigator.pop(ctx);
                    final r = await app.adminSaveAgentControls(
                      userId: '${agent['id']}',
                      floatCap: fc,
                      maxFeedPerTx: mf,
                      dailyFeedCap: dc,
                      canFeed: canFeed,
                      canRefund: canRefund,
                      canRequestSettle: canSettle,
                    );
                    if (!mounted) return;
                    toast(context, _friendly(r.message, r.ok ? 'حُفظت ضوابط الوكيل وفُرضت على الخادم' : 'تعذر حفظ الضوابط'), error: !r.ok);
                    if (r.ok) _reload();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF047857),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  icon: const Icon(Icons.shield_rounded, size: 18),
                  label: const Text('حفظ الضوابط وتفعيلها', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ctrlField(TextEditingController c, String label) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(labelText: '$label — فارغ = بلا حد', filled: true, border: const OutlineInputBorder()),
    );
  }

  // ==================== سجل الوكيل الكامل (v16) ====================
  void _openAgentHistory(Map<String, dynamic> agent) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AgentHistoryPage(walletId: '${agent['walletId']}', agentName: '${agent['fullName']}'),
    ));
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
    toast(context, _friendly(r.message, r.ok ? (approve ? 'اعتُمدت التسوية ونُفذت' : 'رُفض طلب التسوية') : 'تعذر معالجة التسوية'), error: !r.ok);
    if (r.ok) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView(
        // صفحة مستقلة الآن (تُفتح من الإعدادات) — تمرير طبيعي بدل shrinkWrap داخل قائمة أخرى
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        children: [
          // ===== أمانة الوكلاء — رأس الحوكمة =====
          FutureBuilder<Map<String, dynamic>>(
            future: app.adminFetchAgentsFull(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ جلب أمانة الوكلاء…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل بيانات الوكلاء', onRetry: () => context.read<AppState>().bump());
              }
              final escrow = ((snap.data?['escrow'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
              if (escrow.isEmpty) return const SizedBox.shrink();
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.account_balance_rounded, color: Theme.of(context).colorScheme.primary, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('أمانة الوكلاء', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                          Text('إجمالي الجلبيات المحتجزة كأمانة — تغطيتها في بنك الأمانة مضمونة بالقيود المزدوجة', style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: A2Z.ink3Of(context), height: 1.3)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final e in escrow)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1),
                            child: Text(
                              '${ServerAmt.fmt('${e['balance']}')} ${e['currency']}',
                              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: Theme.of(context).colorScheme.primary),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),

          // ===== الوكلاء =====
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('وكلاء التغذية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context))),
                    Text('التمويل • الخصم الإداري • الضوابط • السجل الكامل', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context))),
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
          FutureBuilder<Map<String, dynamic>>(
            future: app.adminFetchAgentsFull(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ تحميل بيانات الوكلاء…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل بيانات الوكلاء', onRetry: () => context.read<AppState>().bump());
              }
              final agents = ((snap.data?['agents'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
              if (agents.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4)),
                  ),
                  child: Text('لا وكلاء بعد — أضف أول وكيل تغذية', style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                );
              }
              return Column(
                children: agents.map((a) => _agentCard(a)).toList(),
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
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ تحميل بيانات الوكلاء…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل بيانات الوكلاء', onRetry: () => context.read<AppState>().bump());
              }
              final settlements = (snap.data?['settlements'] ?? []).where((s) => s['status'] == 'PENDING').toList();
              if (settlements.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4)),
                  ),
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
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: (isIn ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.45)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(isIn ? Icons.upload_rounded : Icons.download_rounded, color: isIn ? A2Z.okOf(context) : A2Z.warnOf(context), size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isIn ? 'تسليم سيولة — ${agentInfo['fullName'] ?? ''}' : 'طلب صرف سيولة — ${agentInfo['fullName'] ?? ''}',
                                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)),
                              ),
                            ),
                            Text(
                              '${ServerAmt.fmt('${s['amount']}')} ${s['currency']}',
                              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: isIn ? A2Z.okOf(context) : A2Z.warnOf(context)),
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
                                  foregroundColor: isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
                                  side: BorderSide(color: (isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C)).withValues(alpha: 0.5)),
                                  // هدف لمس ≥ 44dp
                                  minimumSize: const Size(44, 44),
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
                                  minimumSize: const Size(44, 44),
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
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ تحميل بيانات الوكلاء…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل بيانات الوكلاء', onRetry: () => context.read<AppState>().bump());
              }
              final requests = (snap.data?['requests'] ?? []).take(30).toList();
              if (requests.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4)),
                  ),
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
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4)),
                    ),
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
                                '${r['requestNumber']} • ${isFund ? 'تغذية' : 'استرداد'} • ${_requestStatusLabels[status] ?? status}',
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

  // ==================== بطاقة الوكيل ====================
  Widget _agentCard(Map<String, dynamic> a) {
    final active = a['agentActive'] == true;
    final pockets = _mapList(a['pockets']);
    final controls = a['controls'] == null ? null : Map<String, dynamic>.from(a['controls'] as Map);
    // REQ العميل 30/11: «يطلع اسم الوكيل ورصيده القابل للتغذية وتحته حساباته البنكية والمحافظ»
    final feedAvail = _mapList(a['feedAvailable']);
    final limits = _mapList(a['limits']);
    final accounts = _mapList(a['accounts']);
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: A2Z.okOf(context).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
                child: Icon(Icons.local_atm_rounded, color: A2Z.okOf(context), size: 20),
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
                activeThumbColor: A2Z.okOf(context),
                onChanged: (v) async {
                  // إيقاف وكيل = إجراء حوكمة يؤثر على قدرته على الخدمة — تأكيد صريح قبل التنفيذ
                  if (!v) {
                    final ok = await A2ZDialogs.confirm(
                      context,
                      title: 'إيقاف وكيل ${a['fullName']}؟',
                      message: 'لن يستطيع الوكيل تنفيذ تغذية أو استرداد أو تسوية حتى تعيد تفعيله. جليبته وأمواله تبقى محفوظة.',
                      confirmLabel: 'إيقاف الوكيل',
                      danger: true,
                      icon: Icons.pause_circle_rounded,
                    );
                    if (!ok || !context.mounted) return;
                  }
                  final app = context.read<AppState>();
                  final r = await app.adminToggleAgent('${a['id']}', v);
                  if (context.mounted) toast(context, _friendly(r.message, r.ok ? (v ? 'فُعّل الوكيل' : 'أُوقف الوكيل') : 'تعذر تحديث حالة الوكيل'), error: !r.ok);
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
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          children: [
                            Text('${p['currency']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
                            FittedBox(
                              child: Text(
                                ServerAmt.fmt('${p['cashBalance']}'),
                                style: TextStyle(fontFamily: 'A2Z', fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.okOf(context)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ))
                .toList(),
          ),

          // ===== المتاح للتغذية لكل عملة (بعد السقوف الذاتية والإدارية واستهلاك اليوم) =====
          if (feedAvail.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: feedAvail.map(_feedBadge).toList(),
            ),
            if (feedAvail.any((f) => _num(f['usedToday']) > 0))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'استُخدم اليوم: ${feedAvail.where((f) => _num(f['usedToday']) > 0).map((f) => feeAmt(f['usedToday'], _s(f['currency']))).join(' • ')}',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: A2Z.ink3Of(context)),
                ),
              ),
          ],

          // ===== حساباته البنكية والمحافظ التي تظهر للعملاء =====
          const SizedBox(height: 10),
          _agentAccounts(accounts),

          // ===== حدوده الذاتية وعمولته =====
          const SizedBox(height: 8),
          _agentLimitsLine(limits, pockets, a),

          if (controls != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(controls['canFeed'] == false || controls['canRefund'] == false || controls['canRequestSettle'] == false ? Icons.gpp_bad_rounded : Icons.gpp_good_rounded,
                    size: 14, color: controls['canFeed'] == false || controls['canRefund'] == false || controls['canRequestSettle'] == false ? A2Z.destructiveOf(context) : A2Z.okOf(context)),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'ضوابط: سقف ${controls['floatCap'] ?? 'بلا'} • حد/تغذية ${controls['maxFeedPerTx'] ?? 'بلا'} • يومي ${controls['dailyFeedCap'] ?? 'بلا'}'
                    '${controls['canFeed'] == false ? ' • تغذية موقوفة' : ''}'
                    '${controls['canRefund'] == false ? ' • استرداد موقوف' : ''}'
                    '${controls['canRequestSettle'] == false ? ' • تسوية موقوفة' : ''}',
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: A2Z.inkSoftOf(context)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _actionBtn(
                  label: 'تمويل',
                  icon: Icons.add_card_rounded,
                  color: const Color(0xFF047857),
                  onTap: (a['walletId'] ?? '').toString().isNotEmpty ? () => _fundAgent(a) : null,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _actionBtn(
                  label: 'خصم',
                  icon: Icons.remove_circle_outline_rounded,
                  color: A2Z.destructiveOf(context),
                  onTap: (a['walletId'] ?? '').toString().isNotEmpty ? () => _deductAgent(a) : null,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _actionBtn(
                  label: 'ضوابط',
                  icon: Icons.tune_rounded,
                  color: cs.primary,
                  onTap: () => _controlsAgent(a),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _actionBtn(
                  label: 'السجل',
                  icon: Icons.history_rounded,
                  color: const Color(0xFF6A1B9A),
                  onTap: (a['walletId'] ?? '').toString().isNotEmpty ? () => _openAgentHistory(a) : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// شارة «المتاح للتغذية» لعملة واحدة — null من الخادم = غير محدود عملياً، 0 = مستنفد
  Widget _feedBadge(Map<String, dynamic> f) {
    final cur = _s(f['currency']);
    final avail = f['available'];
    final unlimited = avail == null;
    final zero = !unlimited && _num(avail) <= 0;
    return LimitBadge(
      label: 'المتاح للتغذية $cur',
      value: feeAmt(avail, cur),
      unlimited: unlimited,
      zero: zero,
    );
  }

  /// قائمة حسابات الوكيل (بنك/محفظة) التي تظهر للعملاء — فارغة → تلميح صريح
  Widget _agentAccounts(List<Map<String, dynamic>> accounts) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined, size: 14, color: A2Z.ink3Of(context)),
              const SizedBox(width: 5),
              Text('حساباته', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 11.5, color: A2Z.inkOf(context))),
              const SizedBox(width: 6),
              Expanded(
                child: Text('بنكية ومحافظ — تظهر للعملاء عند اختيار الوكيل', style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          if (accounts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 13, color: A2Z.warnOf(context)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'لم يضف حسابات بعد — لا تظهر للعملاء',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.warnOf(context), fontStyle: FontStyle.italic),
                    ),
                  ),
                ],
              ),
            )
          else
            ...accounts.map(_agentAccountRow),
        ],
      ),
    );
  }

  Widget _agentAccountRow(Map<String, dynamic> acc) {
    final isBank = _s(acc['kind']).toUpperCase() == 'BANK';
    final isActive = acc['active'] != false;
    final color = isBank ? const Color(0xFF0F766E) : const Color(0xFFB45309);
    final number = _s(acc['accountNumber']);
    final iban = _s(acc['iban']);
    final wallet = _s(acc['walletNumber']);
    final cur = _s(acc['currency']);
    final detail = [
      if (number.isNotEmpty) number,
      if (iban.isNotEmpty) 'IBAN $iban',
      if (wallet.isNotEmpty && wallet != number) 'محفظة $wallet',
      if (cur.isNotEmpty) cur,
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(isBank ? Icons.account_balance_rounded : Icons.smartphone_rounded, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: _s(acc['providerName']), style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
                      if (_s(acc['holderName']).isNotEmpty)
                        TextSpan(text: ' • ${_s(acc['holderName'])}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context))),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          StatusChip(isActive ? 'نشط' : 'معطّل', tone: isActive ? 'ok' : 'mute', small: true),
        ],
      ),
    );
  }

  /// «حدوده الذاتية وعمولته»: تغذية X • استرداد Y • تسوية Z • عمولة استرداد N% (سقف 5%)
  Widget _agentLimitsLine(List<Map<String, dynamic>> limits, List<Map<String, dynamic>> pockets, Map<String, dynamic> a) {
    final curs = pockets.map((p) => _s(p['currency'])).where((c) => c.isNotEmpty).toSet().toList();
    if (curs.isEmpty) curs.add('YER');
    final parts = curs.map((c) {
      final l = limits.where((x) => _s(x['currency']) == c).firstOrNull ?? const <String, dynamic>{};
      return '$c: تغذية ${_limLabel(l['feedLimit'])} • استرداد ${_limLabel(l['refundLimit'])} • تسوية ${_limLabel(l['settleLimit'])}';
    });
    final cap = _s(a['maxAgentFeePct']).isEmpty ? '5' : _pctLabel(a['maxAgentFeePct'], '5');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.rule_rounded, size: 14, color: A2Z.ink3Of(context)),
        const SizedBox(width: 5),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'حدوده الذاتية وعمولته: ', style: TextStyle(fontWeight: FontWeight.w900)),
                TextSpan(text: parts.join(' | ')),
                TextSpan(text: ' • عمولة استرداد ${_pctLabel(a['refundFeePct'])}% (سقف $cap%)', style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.okOf(context))),
              ],
            ),
            style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: A2Z.inkSoftOf(context)),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _actionBtn({required String label, required IconData icon, required Color color, VoidCallback? onTap}) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.45)),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        // هدف لمس ≥ 44dp (كان ~34dp)
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 11)),
    );
  }
}

// ============================================================
// صفحة سجل الوكيل الكامل — قيود وتسويات بأرقام القيود (v16)
// ============================================================
class AgentHistoryPage extends StatefulWidget {
  final String walletId;
  final String agentName;

  const AgentHistoryPage({super.key, required this.walletId, required this.agentName});

  @override
  State<AgentHistoryPage> createState() => _AgentHistoryPageState();
}

class _AgentHistoryPageState extends State<AgentHistoryPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AppState>().adminFetchAgentHistory(widget.walletId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر جلب السجل — تحقق من الاتصال';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entries = ((_data['entries'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final settlements = ((_data['settlements'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final pockets = (((_data['wallet'] as Map?)?['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    return Scaffold(
      appBar: A2ZAppBar(title: 'سجل ${widget.agentName}', subtitle: 'كل القيود والتسويات بأرقام القيود المحاسبية'),
      body: _loading
          ? const LoadingView(label: 'جارٍ جلب سجل الوكيل…')
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_off_rounded, size: 40, color: A2Z.destructiveOf(context)),
                      const SizedBox(height: 10),
                      Text(_error!, style: TextStyle(fontSize: 12.5, color: A2Z.inkSoftOf(context))),
                      const SizedBox(height: 12),
                      FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('إعادة المحاولة')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (pockets.isNotEmpty) ...[
                        Text('جلبيات الوكيل الحالية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                        const SizedBox(height: 8),
                        Row(
                          children: pockets
                              .where((p) => (p['currency'] ?? '').toString().isNotEmpty)
                              .map((p) => Expanded(
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 3),
                                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                      decoration: BoxDecoration(
                                        color: cs.primary.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
                                      ),
                                      child: Column(
                                        children: [
                                          Text('${p['currency']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
                                          FittedBox(
                                            child: Text(
                                              ServerAmt.fmt('${p['cashBalance']}'),
                                              style: TextStyle(fontFamily: 'A2Z', fontSize: 13.5, fontWeight: FontWeight.w900, color: cs.primary),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 18),
                      ],
                      Text('قيود الجليبة (الأحدث أولاً)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                      const SizedBox(height: 8),
                      if (entries.isEmpty)
                        _emptyCard('لا قيود على هذه الجليبة بعد')
                      else
                        ...entries.map((e) => _entryTile(e)),
                      const SizedBox(height: 18),
                      Text('سجل التسويات مع الإدارة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                      const SizedBox(height: 8),
                      if (settlements.isEmpty)
                        _emptyCard('لا تسويات مسجلة بعد')
                      else
                        ...settlements.map((s) => _settlementTile(s)),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
    );
  }

  Widget _emptyCard(String msg) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Text(msg, style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
    );
  }

  Widget _entryTile(Map<String, dynamic> e) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // قراءة آمنة: الخادم قد يرسل effect كـ int أو String — cast الصلب كان يُسقط الصفحة
    final effect = _asInt(e['effect']);
    final isUp = effect > 0;
    final color = isUp ? A2Z.okOf(context) : (isDark ? const Color(0xFFFBBF24) : A2Z.warnOf(context));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(isUp ? Icons.south_west_rounded : Icons.north_east_rounded, color: color, size: 18),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _opLabel(e),
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'قيد ${e['entryNumber'] ?? '-'} • ${Dates.ago('${e['createdAt']}')}',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
                ),
              ],
            ),
          ),
          Text(
            '${isUp ? '+' : '-'}${ServerAmt.fmt('${e['amount']}')} ${e['currency']}',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: color),
          ),
        ],
      ),
    );
  }

  Widget _settlementTile(Map<String, dynamic> s) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isIn = s['direction'] == 'IN';
    final status = '${s['status']}';
    final (statusLabel, statusColor) = switch (status) {
      'PENDING' => ('معلقة', isDark ? const Color(0xFFFBBF24) : A2Z.warnOf(context)),
      'APPROVED' => ('معتمدة', A2Z.okOf(context)),
      'REJECTED' => ('مرفوضة', isDark ? const Color(0xFFF87171) : A2Z.destructiveOf(context)),
      _ => ('غير معروفة', cs.onSurfaceVariant),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(isIn ? Icons.upload_rounded : Icons.download_rounded, color: isIn ? A2Z.okOf(context) : (isDark ? const Color(0xFFFBBF24) : A2Z.warnOf(context)), size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isIn ? 'تسليم سيولة للإدارة' : 'طلب صرف سيولة من الإدارة',
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context)),
                ),
                Text(
                  '${Dates.ago('${s['createdAt']}')}'
                  '${(s['entryNumber'] ?? '').toString().isNotEmpty ? ' • قيد ${s['entryNumber']}' : ''}'
                  '${(s['decidedNote'] ?? '').toString().isNotEmpty ? ' • ${s['decidedNote']}' : ''}',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${ServerAmt.fmt('${s['amount']}')} ${s['currency']}', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
              Container(
                margin: const EdgeInsets.only(top: 3),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Text(statusLabel, style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, fontWeight: FontWeight.w900, color: statusColor)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
