// ============================================================
// A2Z HORIZON — شاشة دفعات تسوية التجار (Settlements Lifecycle)
// تغطية كاملة لإجراءات الخادم:
//   1) settlement-batches — قائمة الدفعات مع الربط التفصيلي (GET)
//   2) settlement-build — بناء دفعة من مستحقات التجار (POST)
//   3) settlement-submit — تقديم الدفعة للبنك (POST)
//   4) settlement-acknowledge — إقرار البنك بالاستلام (POST)
//   5) settlement-settle — التنفيذ النهائي وحرق الرصيد (POST)
//   6) settle-provider — تسديد مزود (من أمانة 2104 إلى البنك) (POST)
// دورة الحياة: PENDING → SUBMITTED → ACKNOWLEDGED → SETTLED
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';

class AdminSettlementsView extends StatefulWidget {
  const AdminSettlementsView({super.key});

  @override
  State<AdminSettlementsView> createState() => _AdminSettlementsViewState();
}

class _AdminSettlementsViewState extends State<AdminSettlementsView> {
  int _activeTab = 0;
  int _reloadTick = 0;

  static const _tabLabels = ['دفعات التسوية', 'بناء دفعة', 'تسديد مزود'];
  static const _tabIcons = [
    Icons.payments_rounded,
    Icons.build_rounded,
    Icons.outbox_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.me == null) {
      return Scaffold(
        appBar: A2ZAppBar(title: 'دفعات تسوية التجار'),
        body: const Center(
          child: Text('يرجى تسجيل الدخول أولاً — هذه الشاشة تعمل بالخادم فقط',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
        ),
      );
    }

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'دفعات تسوية التجار',
        subtitle: 'المواصفة 11.1 — دورة الحياة: انتظار ← تقديم ← إقرار ← تنفيذ',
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
              key: ValueKey('stl-tab-$_activeTab'),
              initialValue: _activeTab,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'تبويب التسويات',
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
                _BatchesTab(key: ValueKey('stl-batches-$_reloadTick')),
                _BuildTab(key: ValueKey('stl-build-$_reloadTick')),
                _ProviderSettleTab(key: ValueKey('stl-prov-$_reloadTick')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 1) قائمة الدفعات + دورة الحياة — settlement-batches / submit / acknowledge / settle
// ============================================================
class _BatchesTab extends StatefulWidget {
  const _BatchesTab({super.key});

  @override
  State<_BatchesTab> createState() => _BatchesTabState();
}

class _BatchesTabState extends State<_BatchesTab> {
  final api = AdminFinApi.instance;
  List<Map<String, dynamic>> batches = [];
  String? error;
  String? notice;
  bool busy = false;
  bool acting = false;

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
      final res = await api.settlementBatches();
      if (!mounted) return;
      setState(() => batches = serverRows(res['batches']));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static const _statusInfo = {
    'PENDING': {'text': 'بانتظار التقديم', 'tone': 'mute'},
    'SUBMITTED': {'text': 'مُقدَّم للبنك', 'tone': 'info'},
    'ACKNOWLEDGED': {'text': 'إقرار البنك', 'tone': 'warn'},
    'SETTLED': {'text': 'مُسوّى نهائياً', 'tone': 'ok'},
  };

  Future<void> _submitBatch(Map<String, dynamic> b) async {
    final ok = await confirmMoney(
      context,
      title: 'تقديم الدفعة ${serverText(b, 'batchNumber')} للبنك',
      amountLine:
          'صافي ${serverMoney(b['netAmount'])} ${serverText(b, 'currencyFrom')} إلى حساب التسوية البنكي؟',
      confirmLabel: 'تقديم للبنك',
    );
    if (!ok) return;
    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    try {
      final res = await api.settlementSubmit(batchId: serverText(b, 'id'));
      if (!mounted) return;
      setState(() => notice = 'قُدِّمت الدفعة — مرجع البنك ${serverText(res, 'bankReference')}');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  Future<void> _acknowledgeBatch(Map<String, dynamic> b) async {
    final refCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('إقرار البنك باستلام ${serverText(b, 'batchNumber')}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'إقرار البنك بالاستلام ليس دليلاً على نقل أموال. أدخل مرجع التأكيد الفعلي الذي أصدره البنك:',
              style: TextStyle(fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: refCtrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'مرجع إقرار البنك (bankReference)',
                prefixIcon: Icon(Icons.tag_rounded),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل الإقرار')),
        ],
      ),
    );
    if (ok != true) return;
    final ref = refCtrl.text.trim();
    if (ref.isEmpty) {
      toast(context, 'أدخل مرجع إقرار البنك', error: true);
      return;
    }
    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    try {
      await api.settlementAcknowledge(batchId: serverText(b, 'id'), bankReference: ref);
      if (!mounted) return;
      setState(() => notice = 'سُجّل إقرار البنك — المرجع $ref');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  Future<void> _settleBatch(Map<String, dynamic> b) async {
    final ok = await confirmMoney(
      context,
      title: 'تنفيذ التسوية المحاسبية ${serverText(b, 'batchNumber')}',
      amountLine:
          'حرق الرصيد الرقمي وصرف ${serverMoney(b['netAmount'])} ${serverText(b, 'currencyFrom')} لبنوك التجار؟',
      sub: 'لكل تاجر: قيد D2103/C1101 (أمانة تجار ← بنك) داخل معاملة واحدة قابلة للتراجع',
      confirmLabel: 'تنفيذ التسوية الآن',
    );
    if (!ok) return;
    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    try {
      final res = await api.settlementSettle(batchId: serverText(b, 'id'));
      if (!mounted) return;
      final rawEntries = res['entryNumbers'];
      final entries =
          rawEntries is List ? rawEntries.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : <String>[];
      setState(() => notice =
          'نُفّذت التسوية — ${entries.length} قيد تسوية${entries.isNotEmpty ? ': ${entries.join('، ')}' : ''}');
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
          if (busy) const LinearProgressIndicator(minHeight: 2),
          if (error != null) ServerNotice(message: error!),
          if (notice != null) ServerNotice(message: notice!, error: false),
          ServerSectionHeader(
              title: 'سجل دفعات التسوية (${batches.length})',
              icon: Icons.payments_rounded,
              subtitle: 'الربط التفصيلي لكل تاجر محفوظ بالدفعة — لا تلمس الأرصدة قبل SETTLED'),
          if (batches.isEmpty && !busy)
            const ServerEmpty(
              title: 'لا توجد دفعات تسوية بعد',
              sub: 'ابنِ أول دفعة من مستحقات التجار من تبويب «بناء دفعة»',
              icon: Icons.payments_outlined,
            ),
          for (final b in batches) _buildBatchCard(context, b),
        ],
      ),
    );
  }

  Widget _buildBatchCard(BuildContext context, Map<String, dynamic> b) {
    final status = serverText(b, 'status');
    final info = _statusInfo[status] ?? {'text': status, 'tone': 'mute'};
    final items = serverRows(b['items']);
    final history = serverRows(serverJson(b['statusHistory']));

    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(serverText(b, 'batchNumber'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'monospace')),
              StatusChip(info['text']!, tone: info['tone']!, small: true),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'الدولة / العملة',
              value: '${serverText(b, 'countryFrom')} • ${serverText(b, 'currencyFrom')}',
              icon: Icons.public_rounded),
          ServerInfoRow(
              label: '${serverInt(b['merchantCount']) ?? 0} تاجر — إجمالي المستحق',
              value: serverMoney(b['grossAmount']),
              icon: Icons.storefront_rounded,
              valueColor: A2Z.inkOf(context)),
          ServerInfoRow(
              label: 'رسوم التحويل المصرفية', value: serverMoney(b['bankFeeAmount']), icon: Icons.percent_rounded),
          ServerInfoRow(
              label: 'صافي الصرف لبنوك التجار',
              value: serverMoney(b['netAmount']),
              icon: Icons.trending_down_rounded,
              valueColor: A2Z.okOf(context)),
          if (serverText(b, 'batchReference').isNotEmpty)
            ServerInfoRow(
                label: 'مرجع البنك', value: serverText(b, 'batchReference'), icon: Icons.tag_rounded),
          ServerInfoRow(
              label: 'أوقات الدورة',
              value: '${serverText(b, 'submittedAt').isNotEmpty ? 'تقديم ${_short(serverText(b, 'submittedAt'))}' : '—'}'
                  ' • ${serverText(b, 'acknowledgedAt').isNotEmpty ? 'إقرار ${_short(serverText(b, 'acknowledgedAt'))}' : '—'}'
                  ' • ${serverText(b, 'settledAt').isNotEmpty ? 'تنفيذ ${_short(serverText(b, 'settledAt'))}' : '—'}',
              icon: Icons.schedule_rounded),

          // الربط التفصيلي لكل تاجر
          if (items.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: A2Z.lineOf(context)),
              child: ExpansionTile(
                dense: true,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 4),
                title: Text('تفصيل مستحقات التجار (${items.length})',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
                children: [
                  for (final it in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(serverText(it, 'merchantName'),
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                          Text(
                            '${serverMoney(it['grossAmount'])} ← ${serverMoney(it['netAmount'])}',
                            style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: A2Z.inkSoftOf(context)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

          // سجل الحالة
          if (history.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'مسار الحالة: ${history.map((h) => serverText(h, 'status')).join(' → ')}',
                style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

          const Divider(height: 16),
          // أزرار دورة الحياة
          if (acting)
            const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)))
          else if (status == 'PENDING')
            ServerPrimaryButton(
                label: 'تقديم للبنك', icon: Icons.send_rounded, onPressed: () => _submitBatch(b))
          else if (status == 'SUBMITTED')
            ServerPrimaryButton(
                label: 'تسجيل إقرار البنك',
                icon: Icons.fact_check_rounded,
                onPressed: () => _acknowledgeBatch(b))
          else if (status == 'ACKNOWLEDGED')
            ServerPrimaryButton(
                label: 'تنفيذ التسوية وحرق الرصيد',
                icon: Icons.flash_on_rounded,
                onPressed: () => _settleBatch(b))
          else
            Center(
              child: Text('تمت التسوية واستقرت القيود بالدفتر',
                  style: TextStyle(color: A2Z.okOf(context), fontSize: 11, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }

  static String _short(String iso) => iso.length > 10 ? iso.substring(0, 10) : (iso.isEmpty ? '—' : iso);
}

// ============================================================
// 2) بناء دفعة — POST /admin/settlement-build
// ============================================================
class _BuildTab extends StatefulWidget {
  const _BuildTab({super.key});

  @override
  State<_BuildTab> createState() => _BuildTabState();
}

class _BuildTabState extends State<_BuildTab> {
  final api = AdminFinApi.instance;
  final _feeCtrl = TextEditingController(text: '0');
  String _country = 'YE';
  String _currency = 'YER';
  Map<String, dynamic>? result;
  String? error;
  String? notice;
  bool building = false;

  static const _countries = {'YE': 'اليمن (YE)', 'SA': 'السعودية (SA)', 'AE': 'الإمارات (AE)', 'EG': 'مصر (EG)', 'US': 'أمريكا (US)'};
  static const _currencies = {'YER': 'YER', 'SAR': 'SAR', 'USD': 'USD', 'AED': 'AED', 'EGP': 'EGP'};

  @override
  void dispose() {
    _feeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        if (notice != null) ServerNotice(message: notice!, error: false),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'بناء دفعة تسوية تجار',
                icon: Icons.build_rounded,
                subtitle: 'تجميع المستحقات القابلة للتسوية لكل تاجر بربط تفصيلي — لا تلمس الأرصدة حتى مرحلة التنفيذ',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('bld-country-$_country'),
                      initialValue: _country,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'الدولة', isDense: true, border: OutlineInputBorder()),
                      items: [
                        for (final e in _countries.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _country = v;
                          _currency = switch (v) {
                            'YE' => 'YER',
                            'SA' => 'SAR',
                            'AE' => 'AED',
                            'EG' => 'EGP',
                            _ => 'USD',
                          };
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('bld-currency-$_currency'),
                      initialValue: _currency,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'العملة', isDense: true, border: OutlineInputBorder()),
                      items: [
                        for (final e in _currencies.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _feeCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: const InputDecoration(
                  labelText: 'عمولة البنك (نقطة أساس — 100 = 1%)',
                  prefixIcon: Icon(Icons.percent_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: building ? 'جارٍ البناء…' : 'بناء دفعة التسوية',
                icon: Icons.send_rounded,
                onPressed: building ? null : _build,
              ),
            ],
          ),
        ),
        if (result != null)
          ServerCard(
            borderColor: A2Z.okOf(context).withValues(alpha: 0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(title: 'نتيجة بناء الدفعة', icon: Icons.output_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(
                    label: 'رقم الدفعة', value: serverText(result!, 'batchNumber'), icon: Icons.tag_rounded),
                ServerInfoRow(
                    label: 'عدد التجار', value: '${serverInt(result!['merchantCount']) ?? 0}', icon: Icons.storefront_rounded),
                ServerInfoRow(
                    label: 'إجمالي المستحق', value: serverMoney(result!['grossAmount']), icon: Icons.account_balance_wallet_rounded),
                ServerInfoRow(label: 'رسوم البنك', value: serverMoney(result!['bankFee']), icon: Icons.percent_rounded),
                ServerInfoRow(
                    label: 'الصافي',
                    value: serverMoney(result!['netAmount']),
                    icon: Icons.trending_down_rounded,
                    valueColor: A2Z.okOf(context)),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _build() async {
    final feeTxt = _feeCtrl.text.trim();
    final feeBps = int.tryParse(feeTxt);
    if (feeTxt.isEmpty || feeBps == null || feeBps < 0 || feeBps > 10000) {
      toast(context, 'أدخل عمولة البنك كنقطة أساس بين 0 و10000 (100 = 1%)', error: true);
      return;
    }
    setState(() {
      building = true;
      error = null;
      notice = null;
      result = null;
    });
    try {
      final res = await api.settlementBuild(
          countryCode: _country, currency: _currency, bankFeeBps: feeBps);
      if (!mounted) return;
      setState(() {
        result = res;
        notice = 'بُنيت الدفعة ${serverText(res, 'batchNumber')} لـ ${serverInt(res['merchantCount']) ?? 0} تاجر';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => building = false);
    }
  }
}

// ============================================================
// 3) تسديد مزود — POST /admin/settle-provider
// ============================================================
class _ProviderSettleTab extends StatefulWidget {
  const _ProviderSettleTab({super.key});

  @override
  State<_ProviderSettleTab> createState() => _ProviderSettleTabState();
}

class _ProviderSettleTabState extends State<_ProviderSettleTab> {
  final api = AdminFinApi.instance;
  final _amountCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _billCtrl = TextEditingController();
  String _country = 'YE';
  String _currency = 'YER';
  Map<String, dynamic>? result;
  String? error;
  String? notice;
  bool submitting = false;

  static const _countries = {'YE': 'اليمن (YE)', 'SA': 'السعودية (SA)', 'AE': 'الإمارات (AE)', 'EG': 'مصر (EG)', 'US': 'أمريكا (US)'};
  static const _currencies = {'YER': 'YER', 'SAR': 'SAR', 'USD': 'USD', 'AED': 'AED', 'EGP': 'EGP'};

  @override
  void dispose() {
    _amountCtrl.dispose();
    _nameCtrl.dispose();
    _billCtrl.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    if (amount.isEmpty || double.tryParse(amount) == null || (double.tryParse(amount) ?? 0) <= 0) {
      toast(context, 'أدخل مبلغ التسديد (أكبر من صفر)', error: true);
      return;
    }
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      toast(context, 'أدخل اسم المزود', error: true);
      return;
    }
    final billId = _billCtrl.text.trim();
    if (billId.isEmpty) {
      toast(context, 'أدخل معرف الفاتورة (billId)', error: true);
      return;
    }
    final ok = await confirmMoney(
      context,
      title: 'تسديد مزود $name',
      amountLine: 'صرف $amount $_currency من أمانة المزودين (2104) إلى البنك؟',
      confirmLabel: 'تنفيذ التسديد',
    );
    if (!ok) return;
    setState(() {
      submitting = true;
      error = null;
      notice = null;
      result = null;
    });
    try {
      final res = await api.settleProvider(
        amount: amount,
        currency: _currency,
        providerName: name,
        providerCountry: _country,
        billId: billId,
      );
      if (!mounted) return;
      final entry = serverMap(res['entry']);
      setState(() => notice = 'تم التسديد — القيد ${serverText(entry, 'entryNumber')}');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        if (notice != null) ServerNotice(message: notice!, error: false),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'تسديد مزود خدمة',
                icon: Icons.outbox_rounded,
                subtitle: 'صرف أمانة المزودين (2104) إلى البنك مع ربط الفاتورة — يتطلب إيصال مزود موثقاً على الخادم',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _billCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'معرف الفاتورة (billId)',
                  prefixIcon: Icon(Icons.receipt_long_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم المزود (providerName)',
                  prefixIcon: Icon(Icons.business_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('prov-country-$_country'),
                      initialValue: _country,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'دولة المزود', isDense: true, border: OutlineInputBorder()),
                      items: [
                        for (final e in _countries.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setState(() => _country = v ?? 'YE'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('prov-currency-$_currency'),
                      initialValue: _currency,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'العملة', isDense: true, border: OutlineInputBorder()),
                      items: [
                        for (final e in _currencies.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                    ),
                  ),
                ],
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
                  labelText: 'المبلغ ($_currency)',
                  prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: submitting ? 'جارٍ التسديد…' : 'تنفيذ تسديد المزود',
                icon: Icons.payments_rounded,
                onPressed: submitting ? null : submit,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
