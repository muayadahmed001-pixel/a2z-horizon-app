// ============================================================
// A2Z HORIZON — إدارة الأسعار وعروض الصرف والمراجع الإقليمية
// المصدر: GET /admin/rates + POST set-rate + POST set-metal-price
// + GET /admin/fx-quotes + POST fx-quote-create
// + /admin/yer-regional-fx/{list|status|propose-v1|approve-v1|revoke-v1|void-v1}
// ============================================================
import 'package:flutter/material.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminFxAdminView extends StatefulWidget {
  const AdminFxAdminView({super.key});

  @override
  State<AdminFxAdminView> createState() => _AdminFxAdminViewState();
}

class _AdminFxAdminViewState extends State<AdminFxAdminView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'الأسعار وعروض الصرف',
      body: Column(
        children: [
          Material(
            color: A2Z.surfaceOf(context),
            child: TabBar(
              controller: _tabController,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
              tabs: const [
                Tab(icon: Icon(Icons.currency_exchange_outlined, size: 16), text: 'الأسعار والمعادن'),
                Tab(icon: Icon(Icons.request_quote_outlined, size: 16), text: 'عروض الصرف'),
                Tab(icon: Icon(Icons.map_outlined, size: 16), text: 'مراجع الريال الإقليمية'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _RatesTab(),
                _FxQuotesTab(),
                _YerFxTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب 1: الأسعار والمعادن — rates + set-rate + set-metal-price
// ============================================================
class _RatesTab extends StatefulWidget {
  const _RatesTab();

  @override
  State<_RatesTab> createState() => _RatesTabState();
}

class _RatesTabState extends State<_RatesTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _rates = [];
  List<Map<String, dynamic>> _metals = [];
  String? _error;
  bool _loading = true;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;

  final _fromCtrl = TextEditingController();
  final _toCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _metalPriceCtrl = TextEditingController();
  String _metalType = 'GOLD';
  String _metalCurrency = 'YER';

  static const _currencies = {'YER': 'ريال يمني', 'SAR': 'ريال سعودي', 'USD': 'دولار أمريكي', 'AED': 'درهم إماراتي', 'EGP': 'جنيه مصري'};

  @override
  void initState() {
    super.initState();
    _fromCtrl.text = 'YER';
    _toCtrl.text = 'SAR';
    _load();
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _rateCtrl.dispose();
    _metalPriceCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rates.isEmpty && _metals.isEmpty;
      _error = null;
    });
    try {
      final res = await api.rates();
      if (!mounted) return;
      setState(() {
        _rates = serverRows(res['rates']);
        _metals = serverRows(res['metals']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setRate() async {
    final from = _fromCtrl.text.trim().toUpperCase();
    final to = _toCtrl.text.trim().toUpperCase();
    final rate = _rateCtrl.text.trim();
    if (from.isEmpty || to.isEmpty || from == to) {
      setState(() => _actionError = 'اختر عملتين مختلفتين');
      return;
    }
    if (!RegExp(r'^\d{1,12}(\.\d{1,8})?$').hasMatch(rate)) {
      setState(() => _actionError = 'السعر نص عشري موجب بدقة لا تتجاوز 8 منازل');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.setRate(from: from, to: to, rate: rate);
      if (!mounted) return;
      setState(() =>
          _actionOk = 'حُدّث الزوج ${serverText(res, 'from')}/${serverText(res, 'to')} = ${serverMoney(res['rate'])} والعكسي ${serverMoney(res['inverseRate'])} — مرجع داخلي فقط');
      _rateCtrl.clear();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setMetalPrice() async {
    final price = _metalPriceCtrl.text.trim();
    if (!RegExp(r'^\d{1,12}(\.\d{1,8})?$').hasMatch(price) || price == '0') {
      setState(() => _actionError = 'سعر المعدن يجب أن يكون رقماً أكبر من صفر');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      await api.setMetalPrice(metalType: _metalType, currency: _metalCurrency, price: price);
      if (!mounted) return;
      setState(() => _actionOk = 'حُدّث سعر ${_metalType == 'GOLD' ? 'الذهب' : 'الفضة'} بعملة $_metalCurrency');
      _metalPriceCtrl.clear();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _rates.isEmpty && _metals.isEmpty) return GovLoading('جارٍ جلب الأسعار الحالية…');
    if (_error != null && _rates.isEmpty && _metals.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          ServerNotice(
            message: 'الأسعار مراجع داخلية لخزينة المنصة — لا تفعّل صرفاً إقليمياً ولا تنفيذاً مالياً',
            error: false,
          ),
          const ServerSectionHeader(title: 'تحديث زوج عملات (الاتجاهان معاً)', icon: Icons.currency_exchange_rounded),
          const SizedBox(height: 10),
          ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _fromCtrl.text,
                        isExpanded: true,
                        items: _currencies.keys
                            .map((c) => DropdownMenuItem(value: c, child: Text('$c — ${_currencies[c]}')))
                            .toList(),
                        onChanged: (v) => setState(() => _fromCtrl.text = v ?? _fromCtrl.text),
                        decoration: _fieldDecoration('من عملة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _toCtrl.text,
                        isExpanded: true,
                        items: _currencies.keys
                            .map((c) => DropdownMenuItem(value: c, child: Text('$c — ${_currencies[c]}')))
                            .toList(),
                        onChanged: (v) => setState(() => _toCtrl.text = v ?? _toCtrl.text),
                        decoration: _fieldDecoration('إلى عملة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _rateCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _fieldDecoration('السعر (نص عشري ≤8 منازل)').copyWith(prefixIcon: const Icon(Icons.sell_outlined)),
                ),
                const SizedBox(height: 12),
                ServerPrimaryButton(
                  label: _busy ? 'جارٍ التحديث…' : 'تحديث الزوج والسعر العكسي',
                  icon: Icons.save_outlined,
                  onPressed: _busy ? null : _setRate,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const ServerSectionHeader(title: 'تحديث سعر معدن (للغرام)', icon: Icons.auto_awesome_outlined),
          const SizedBox(height: 10),
          ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _metalType,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 'GOLD', child: Text('ذهب')),
                          DropdownMenuItem(value: 'SILVER', child: Text('فضة')),
                        ],
                        onChanged: (v) => setState(() => _metalType = v ?? 'GOLD'),
                        decoration: _fieldDecoration('المعدن'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _metalCurrency,
                        isExpanded: true,
                        items: _currencies.keys.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) => setState(() => _metalCurrency = v ?? 'YER'),
                        decoration: _fieldDecoration('العملة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _metalPriceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _fieldDecoration('السعر لكل غرام').copyWith(prefixIcon: const Icon(Icons.scale_outlined)),
                ),
                const SizedBox(height: 12),
                ServerSecondaryButton(
                  label: _busy ? 'جارٍ التحديث…' : 'تحديث سعر المعدن',
                  icon: Icons.save_outlined,
                  onPressed: _busy ? null : _setMetalPrice,
                ),
              ],
            ),
          ),
          if (_actionOk != null) ...[
            const SizedBox(height: 10),
            ServerNotice(message: _actionOk!, error: false),
          ],
          if (_actionError != null) ...[
            const SizedBox(height: 10),
            ServerNotice(message: _actionError!),
          ],
          const SizedBox(height: 16),
          ServerSectionHeader(title: 'أسعار العملات الحالية (${_rates.length})', icon: Icons.attach_money_rounded),
          const SizedBox(height: 10),
          if (_rates.isEmpty)
            const ServerEmpty(title: 'لا أزواج أسعار بعد', icon: Icons.attach_money_rounded)
          else
            ..._rates.map((r) => ServerCard(
                  child: ServerInfoRow(
                    label: '${serverText(r, 'fromCurrency')} → ${serverText(r, 'toCurrency')}',
                    value: serverMoney(r['rate']),
                    icon: Icons.swap_horiz_rounded,
                  ),
                )),
          const SizedBox(height: 12),
          ServerSectionHeader(title: 'أسعار المعادن (${_metals.length})', icon: Icons.auto_awesome_outlined),
          const SizedBox(height: 10),
          if (_metals.isEmpty)
            const ServerEmpty(title: 'لا أسعار معادن بعد', icon: Icons.auto_awesome_outlined)
          else
            ..._metals.map((m) => ServerCard(
                  child: ServerInfoRow(
                    label: '${serverText(m, 'metalType') == 'GOLD' ? 'ذهب' : 'فضة'} — ${serverText(m, 'currency')}',
                    value: '${serverMoney(m['pricePerGram'])} / غرام',
                    icon: Icons.scale_rounded,
                  ),
                )),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: A2Z.softBgOf(context),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );
}

// ============================================================
// تبويب 2: عروض الصرف — fx-quotes + fx-quote-create
// ============================================================
class _FxQuotesTab extends StatefulWidget {
  const _FxQuotesTab();

  @override
  State<_FxQuotesTab> createState() => _FxQuotesTabState();
}

class _FxQuotesTabState extends State<_FxQuotesTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _quotes = [];
  String? _error;
  bool _loading = true;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;

  final _fromCtrl = TextEditingController(text: 'YER');
  final _toCtrl = TextEditingController(text: 'USD');
  final _rateCtrl = TextEditingController();
  final _minutesCtrl = TextEditingController(text: '15');

  static const _currencies = {'YER': 'YER', 'SAR': 'SAR', 'USD': 'USD', 'AED': 'AED', 'EGP': 'EGP'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _rateCtrl.dispose();
    _minutesCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _quotes.isEmpty;
      _error = null;
    });
    try {
      final res = await api.fxQuotes();
      if (!mounted) return;
      setState(() => _quotes = serverRows(res['quotes']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final from = _fromCtrl.text.trim().toUpperCase();
    final to = _toCtrl.text.trim().toUpperCase();
    final rate = _rateCtrl.text.trim();
    final minutes = int.tryParse(_minutesCtrl.text.trim()) ?? 0;
    if (from.isEmpty || to.isEmpty || from == to) {
      setState(() => _actionError = 'اختر عملتين مختلفتين');
      return;
    }
    if (!RegExp(r'^\d{1,12}(\.\d{1,8})?$').hasMatch(rate)) {
      setState(() => _actionError = 'السعر نص عشري موجب بدقة لا تتجاوز 8 منازل');
      return;
    }
    if (minutes < 1 || minutes > 60) {
      setState(() => _actionError = 'الصلاحية بين دقيقة و60 دقيقة');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.fxQuoteCreate(
          fromCurrency: from, toCurrency: to, rate: rate, validMinutes: minutes);
      if (!mounted) return;
      setState(() => _actionOk =
          'أُنشئ العرض ${serverText(res, 'quoteNumber')} بسعر ${serverMoney(res['rate'])} وصلاحية حتى ${serverDate(res['validUntil'])} — مرجع معتمد فقط دون تنفيذ');
      _rateCtrl.clear();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _quotes.isEmpty) return GovLoading('جارٍ جلب عروض الصرف…');
    if (_error != null && _quotes.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          ServerNotice(
            message: 'العرض المعتمد يجمّد سعراً موثقاً بصلاحية إلزامية — لا تنفيذ مالي ولا سعر إقليمي يمني',
            error: false,
          ),
          const ServerSectionHeader(title: 'إنشاء عرض صرف معتمد', icon: Icons.post_add_outlined),
          const SizedBox(height: 10),
          ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _fromCtrl.text,
                        isExpanded: true,
                        items: _currencies.keys.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) => setState(() => _fromCtrl.text = v ?? _fromCtrl.text),
                        decoration: _deco('من عملة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _toCtrl.text,
                        isExpanded: true,
                        items: _currencies.keys.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) => setState(() => _toCtrl.text = v ?? _toCtrl.text),
                        decoration: _deco('إلى عملة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _rateCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _deco('السعر').copyWith(prefixIcon: const Icon(Icons.sell_outlined)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _minutesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _deco('صلاحية (دقيقة)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('يجب أن يطابق السعر جدول الزوج المباشر المحدث حديثاً — اعتمده من تبويب الأسعار أولاً',
                    style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                const SizedBox(height: 10),
                ServerPrimaryButton(
                  label: _busy ? 'جارٍ الإنشاء…' : 'إنشاء العرض المعتمد',
                  icon: Icons.request_quote_outlined,
                  onPressed: _busy ? null : _create,
                ),
                if (_actionOk != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionOk!, error: false),
                ],
                if (_actionError != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionError!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          ServerSectionHeader(title: 'العروض (${_quotes.length})', icon: Icons.request_quote_outlined),
          const SizedBox(height: 10),
          if (_quotes.isEmpty)
            const ServerEmpty(title: 'لا عروض صرف بعد', icon: Icons.request_quote_outlined)
          else
            ..._quotes.map((q) => ServerCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(serverText(q, 'quoteNumber'),
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.primaryOf(context))),
                          ),
                          GovStateChip(status: serverText(q, 'status')),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ServerInfoRow(
                          label: 'الزوج',
                          value: '${serverText(q, 'fromCurrency')} → ${serverText(q, 'toCurrency')}'),
                      ServerInfoRow(label: 'السعر', value: serverMoney(q['rate']), icon: Icons.sell_outlined),
                      ServerInfoRow(label: 'المصدر', value: serverText(q, 'rateSource')),
                      ServerInfoRow(label: 'من', value: serverDate(q['validFrom'])),
                      ServerInfoRow(label: 'حتى', value: serverDate(q['validUntil'])),
                      if (serverText(q, 'usedByPaymentId').isNotEmpty)
                        ServerInfoRow(label: 'استُخدم في دفعة', value: serverText(q, 'usedByPaymentId')),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  InputDecoration _deco(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: A2Z.softBgOf(context),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );
}

// ============================================================
// تبويب 3: مراجع الريال الإقليمية (YER-N / YER-S) — مرجع معلوماتي فقط
// list + propose-v1 + approve-v1 + revoke-v1 + status + void-v1
// ============================================================
class _YerFxTab extends StatefulWidget {
  const _YerFxTab();

  @override
  State<_YerFxTab> createState() => _YerFxTabState();
}

class _YerFxTabState extends State<_YerFxTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _references = [];
  String? _error;
  bool _loading = true;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;
  String _zoneFilter = 'ALL';
  GovOperation? _pending;
  final _statusKeyCtrl = TextEditingController();

  // حقول نموذج الاقتراح
  String _zone = 'YER-N';
  String _pair = 'YER/SAR';
  final _rateCtrl = TextEditingController();
  final _labelCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _shaCtrl = TextEditingController();
  String _validMinutes = '30';

  static const _pairs = {
    'YER/SAR': ('YER', 'SAR'),
    'YER/USD': ('YER', 'USD'),
    'YER/AED': ('YER', 'AED'),
    'YER/EGP': ('YER', 'EGP'),
    'SAR/YER': ('SAR', 'YER'),
    'USD/YER': ('USD', 'YER'),
    'AED/YER': ('AED', 'YER'),
    'EGP/YER': ('EGP', 'YER'),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _labelCtrl.dispose();
    _refCtrl.dispose();
    _shaCtrl.dispose();
    _statusKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _references.isEmpty;
      _error = null;
    });
    try {
      final res = await api.yerFxList(zone: _zoneFilter == 'ALL' ? null : _zoneFilter);
      if (!mounted) return;
      setState(() => _references = serverRows(res['references']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// توقيت UTC بالميلي ثانية بدقة الخادم: 2025-01-01T10:00:00.000Z
  String _utcIsoNow({int addSeconds = 0, int addMinutes = 0}) {
    final now = DateTime.now().toUtc().add(Duration(seconds: addSeconds, minutes: addMinutes));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}T${two(now.hour)}:${two(now.minute)}:${two(now.second)}.${(now.millisecond).toString().padLeft(3, '0')}Z';
  }

  Future<void> _propose() async {
    final rate = _rateCtrl.text.trim();
    final label = _labelCtrl.text.trim();
    final ref = _refCtrl.text.trim();
    final sha = _shaCtrl.text.trim().toLowerCase();
    final minutes = int.tryParse(_validMinutes) ?? 0;
    if (!RegExp(r'^(0|[1-9]\d{0,11})(\.\d{1,8})?$').hasMatch(rate)) {
      setState(() => _actionError = 'السعر نص عشري موجب إلى 8 منازل');
      return;
    }
    if (label.isEmpty || label.length > 100) {
      setState(() => _actionError = 'وصف المصدر مطلوب حتى 100 حرفاً');
      return;
    }
    if (ref.isEmpty || ref.length > 160) {
      setState(() => _actionError = 'مرجع المصدر مطلوب حتى 160 حرفاً');
      return;
    }
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) || sha == '0' * 64) {
      setState(() => _actionError = 'بصمة الدليل SHA-256 سداسية بـ 64 حرفاً');
      return;
    }
    if (minutes < 1 || minutes > 60) {
      setState(() => _actionError = 'الصلاحية من دقيقة إلى 60 دقيقة');
      return;
    }
    if (_busy) return;
    final (from, to) = _pairs[_pair]!;
    final observedAt = _utcIsoNow(addSeconds: -2);
    final validUntil = _utcIsoNow(addMinutes: minutes);
    final body = {
      'zone': _zone,
      'fromCurrency': from,
      'toCurrency': to,
      'rate': rate,
      'sourceLabel': label,
      'sourceReference': ref,
      'evidenceSha256': sha,
      'observedAt': observedAt,
      'validUntil': validUntil,
    };
    final key = govYerFxOperationKey();
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.yerFxPropose(
        zone: _zone,
        fromCurrency: from,
        toCurrency: to,
        rate: rate,
        sourceLabel: label,
        sourceReference: ref,
        evidenceSha256: sha,
        observedAt: observedAt,
        validUntil: validUntil,
        key: key,
      );
      if (!mounted) return;
      final reference = serverMap(res['reference']);
      setState(() => _actionOk =
          'سُجّل الاقتراح ${reference == null ? '' : serverText(reference, 'id')} — بانتظار اعتماد مسؤول مستقل');
      _rateCtrl.clear();
      _shaCtrl.clear();
      await _load();
    } catch (e) {
      // فشل شبكة غير مؤكد (لا كود حالة) → شريط متابعة العملية (status + void)
      if (mounted) {
        final uncertain = e is ApiException && e.statusCode == null;
        setState(() {
          if (uncertain) {
            _pending = api.trackFailedOperation(
                key: key,
                action: 'propose-v1',
                body: body,
                statusPath: AdminGovPaths.yerFxStatus,
                label: 'اقتراح مرجع إقليمي — النتيجة غير مؤكدة');
          }
          _actionError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اعتماد مرجع معلوماتي؟', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text(
          'أقرّ أن هذا مرجع معلوماتي فقط (REFERENCE ONLY): لا تحويل، لا تنفيذ، لا عمولة.\nيجب أن تكون مسؤولاً مستقلاً عن مقدم الاقتراح.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أقرّ وأعتمد')),
        ],
      ),
    );
    if (ok != true) return;
    if (_busy) return;
    final key = govYerFxOperationKey();
    final body = {
      'id': serverText(row, 'id'),
      'expectedSnapshot': serverText(row, 'snapshot'),
      'confirmReferenceOnly': true,
    };
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.yerFxApprove(
          id: serverText(row, 'id'), expectedSnapshot: serverText(row, 'snapshot'), key: key);
      if (!mounted) return;
      setState(() => _actionOk =
          'اعتُمد المرجع — استُبدل به ${serverTextOf(res['supersededCount'])} مرجعاً أقدم');
      await _load();
    } catch (e) {
      if (mounted) {
        final uncertain = e is ApiException && e.statusCode == null;
        setState(() {
          if (uncertain) {
            _pending = api.trackFailedOperation(
                key: key,
                action: 'approve-v1',
                body: body,
                statusPath: AdminGovPaths.yerFxStatus,
                label: 'اعتماد مرجع إقليمي — النتيجة غير مؤكدة');
          }
          _actionError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(Map<String, dynamic> row) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سحب المرجع؟', style: TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'سبب السحب (حتى 160 حرفاً)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اسحب المرجع')),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true) return;
    if (reason.isEmpty || reason.length > 160) {
      setState(() => _actionError = 'سبب السحب مطلوب حتى 160 حرفاً');
      return;
    }
    if (_busy) return;
    final key = govYerFxOperationKey();
    final body = {
      'id': serverText(row, 'id'),
      'expectedSnapshot': serverText(row, 'snapshot'),
      'reason': reason,
    };
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      await api.yerFxRevoke(
          id: serverText(row, 'id'), expectedSnapshot: serverText(row, 'snapshot'), reason: reason, key: key);
      if (!mounted) return;
      setState(() => _actionOk = 'سُحب المرجع');
      await _load();
    } catch (e) {
      if (mounted) {
        final uncertain = e is ApiException && e.statusCode == null;
        setState(() {
          if (uncertain) {
            _pending = api.trackFailedOperation(
                key: key,
                action: 'revoke-v1',
                body: body,
                statusPath: AdminGovPaths.yerFxStatus,
                label: 'سحب مرجع إقليمي — النتيجة غير مؤكدة');
          }
          _actionError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lookupStatus() async {
    final key = _statusKeyCtrl.text.trim();
    if (key.isEmpty) {
      setState(() => _actionError = 'أدخل مفتاح العملية');
      return;
    }
    setState(() {
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.yerFxStatus(key);
      if (!mounted) return;
      final found = serverBool(res['found']);
      final voided = serverBool(res['voided']);
      final receipt = serverMap(res['receipt']);
      final reference = receipt == null ? null : serverMap(receipt['reference']);
      setState(() => _actionOk = found
          ? 'العملية ${serverText(res, 'operation')} مكتملة — المرجع ${reference == null ? '—' : serverText(reference, 'id')} (${govStatusLabel(serverText(reference ?? const {}, 'status'))})'
          : voided
              ? 'نية ملغاة (منع التنفيذ) — ${serverText(res, 'operation')}'
              : 'لا سجل مكتمل لهذا المفتاح');
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    }
  }

  Future<void> _voidPending() async {
    final op = _pending;
    if (op == null || op.requestHash == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء النية؟', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('يمنع نهائياً أي تنفيذ مؤجل لنفس المفتاح على الخادم (tombstone). لا رجعة بعده.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('امنع التنفيذ')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await api.yerFxVoid(
          key: op.key, action: op.action, requestHash: op.requestHash!, originalBody: op.body);
      if (!mounted) return;
      setState(() {
        _pending = null;
        _actionOk = 'مُنعت النية نهائياً — المفتاح لا يقبل أي تنفيذ لاحق';
      });
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _references.isEmpty) return GovLoading('جارٍ جلب المراجع الإقليمية…');
    if (_error != null && _references.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          ServerNotice(
            message: 'النطاقات YER-N / YER-S تسميات نطاق لا عملات — مراجع معلوماتية بشهادة مسؤولين فقط، بلا أي حركة مالية',
            error: false,
          ),
          // فلتر النطاق
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _zoneFilter,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('كل النطاقات')),
                    DropdownMenuItem(value: 'YER-N', child: Text('شمال — YER-N')),
                    DropdownMenuItem(value: 'YER-S', child: Text('جنوب — YER-S')),
                  ],
                  onChanged: (v) {
                    setState(() => _zoneFilter = v ?? 'ALL');
                    _load();
                  },
                  decoration: _deco('نطاق العرض'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // شريط متابعة عملية غير مؤكدة (status + void)
          if (_pending != null) ...[
            GovOpStatusBanner(
              operation: _pending!,
              poller: api.yerFxStatus,
              onCompleted: (_) {
                if (mounted) {
                  setState(() {
                    _pending = null;
                    _actionOk = 'اكتملت العملية على الخادم';
                  });
                  _load();
                }
              },
              onVoided: _voidPending,
            ),
            if (_busy)
              ServerSecondaryButton(label: 'جارٍ منع النية…', onPressed: null)
            else
              ServerSecondaryButton(
                label: 'امنع التنفيذ نهائياً (void-v1)',
                icon: Icons.block_rounded,
                onPressed: _voidPending,
              ),
            const SizedBox(height: 12),
          ],
          const ServerSectionHeader(title: 'اقتراح مرجع إقليمي جديد', icon: Icons.post_add_outlined),
          const SizedBox(height: 10),
          ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _zone,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 'YER-N', child: Text('شمال — YER-N')),
                          DropdownMenuItem(value: 'YER-S', child: Text('جنوب — YER-S')),
                        ],
                        onChanged: (v) => setState(() => _zone = v ?? 'YER-N'),
                        decoration: _deco('النطاق'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: _pair,
                        isExpanded: true,
                        items: _pairs.keys.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                        onChanged: (v) => setState(() => _pair = v ?? 'YER/SAR'),
                        decoration: _deco('الاتجاه'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _rateCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _deco('السعر').copyWith(prefixIcon: const Icon(Icons.sell_outlined)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _validMinutes,
                        isExpanded: true,
                        items: ['5', '15', '30', '45', '60']
                            .map((m) => DropdownMenuItem(value: m, child: Text('$m د')))
                            .toList(),
                        onChanged: (v) => setState(() => _validMinutes = v ?? '30'),
                        decoration: _deco('الصلاحية'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _labelCtrl,
                  decoration: _deco('وصف المصدر (حتى 100 حرفاً)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _refCtrl,
                  decoration: _deco('مرجع المصدر (حتى 160 حرفاً)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _shaCtrl,
                  decoration: _deco('بصمة دليل SHA-256 (64 حرفاً سداسياً)')
                      .copyWith(prefixIcon: const Icon(Icons.fingerprint_rounded)),
                ),
                const SizedBox(height: 12),
                ServerPrimaryButton(
                  label: _busy ? 'جارٍ الإرسال…' : 'اقتراح المرجع (propose-v1)',
                  icon: Icons.add_circle_outline,
                  onPressed: _busy ? null : _propose,
                ),
                if (_actionOk != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionOk!, error: false),
                ],
                if (_actionError != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionError!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          // استعلام حالة عملية بمفتاح
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(title: 'استعلام حالة عملية (status)', icon: Icons.search_rounded),
                const SizedBox(height: 10),
                TextField(
                  controller: _statusKeyCtrl,
                  decoration: _deco('مفتاح العملية (8–128 حرفاً)'),
                ),
                const SizedBox(height: 10),
                ServerSecondaryButton(label: 'استعلام', icon: Icons.search_rounded, onPressed: _lookupStatus),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ServerSectionHeader(title: 'المراجع (${_references.length})', icon: Icons.map_outlined),
          const SizedBox(height: 10),
          if (_references.isEmpty)
            const ServerEmpty(
              title: 'لا مراجع إقليمية بعد',
              sub: 'لم تُقترح أي مراجع معلوماتية في هذا النطاق',
              icon: Icons.map_outlined,
            )
          else
            ..._references.map((r) => _referenceCard(context, r)),
        ],
      ),
    );
  }

  Widget _referenceCard(BuildContext context, Map<String, dynamic> r) {
    final status = serverText(r, 'status');
    final canApprove = status == 'PENDING';
    final canRevoke = status == 'PENDING' || status == 'APPROVED';
    return ServerCard(
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.map_outlined, size: 16, color: A2Z.primaryOf(context)),
              const SizedBox(width: 7),
              Expanded(
                child: Text('${serverText(r, 'zone')} • ${serverText(r, 'fromCurrency')}/${serverText(r, 'toCurrency')}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              GovStateChip(status: status),
            ],
          ),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'السعر', value: serverMoney(r['rate']), icon: Icons.sell_outlined),
          ServerInfoRow(label: 'المصدر', value: serverText(r, 'sourceLabel'), icon: Icons.source_outlined),
          ServerInfoRow(label: 'مرجع المصدر', value: serverText(r, 'sourceReference')),
          ServerInfoRow(label: 'الدليل', value: serverHashShort(r['evidenceSha256']), icon: Icons.fingerprint_rounded),
          ServerInfoRow(label: 'الرصد', value: serverDate(r['observedAt'])),
          ServerInfoRow(label: 'تنتهي', value: serverDate(r['validUntil'])),
          ServerInfoRow(label: 'المقترح', value: serverText(r, 'proposedBy')),
          if (r['approvedBy'] != null) ServerInfoRow(label: 'المعتمد', value: serverText(r, 'approvedBy')),
          ServerInfoRow(label: 'مراجعة رقم', value: serverTextOf(r['revision'])),
          if (serverText(r, 'endReason').isNotEmpty)
            ServerInfoRow(label: 'سبب الإنهاء', value: serverText(r, 'endReason'), valueColor: A2Z.warnOf(context)),
          ServerInfoRow(
              label: 'صلاحية الاعتماد', value: serverBool(r['approvalWindowValid']) ? 'سارية' : 'منتهية/غير مكتملة'),
          const SizedBox(height: 10),
          Row(
            children: [
              if (canApprove)
                Expanded(
                  child: ServerPrimaryButton(
                    label: _busy ? '…' : 'اعتمد (approve-v1)',
                    icon: Icons.verified_outlined,
                    onPressed: _busy ? null : () => _approve(r),
                  ),
                ),
              if (canApprove && canRevoke) const SizedBox(width: 8),
              if (canRevoke)
                Expanded(
                  child: ServerSecondaryButton(
                    label: _busy ? '…' : 'اسحب (revoke-v1)',
                    icon: Icons.back_hand_outlined,
                    onPressed: _busy ? null : () => _revoke(r),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _deco(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: A2Z.softBgOf(context),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );
}
