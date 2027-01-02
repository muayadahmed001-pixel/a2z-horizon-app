// ============================================================
// A2Z HORIZON — بوابة المزود: لوحة إدارة مالك شبكة الواي فاي أو
// غرفة/شركة التوصيل (v16.48 — طلب العميل 02/01).
//
// تُبنى بالكامل فوق سلسلة /api/registry الموجودة والمختبرة في الخلفية
// (tests/wifi-*.test.ts و tests/delivery-*.test.ts و tests/provider-team.test.ts)
// بلا أي تعديل خلفي. كل العمليات تخطيط وتجهيز ومراجعة: تسجيل معتمد →
// مسودة مساحة عمل + فريق + كتالوج باقات ومخزون مشفّر (واي فاي) أو مناطق
// تسعير وجدول كباتن (توصيل) → تقديم جاهزية → مراجعة إدارة. التفعيل
// النهائي والتشغيل المالي بيد الإدارة حصراً (activationAvailable:false
// عقد ثابت من الخادم) — اللوحة تعرض هذا بوضوح ولا تخترع أي عملية
// بيع أو رسوم أو تفعيل غير موجودة في النموذج.
//
// عقود الأحمولة (مطابقة للخادم حرفياً):
//  • كل POST يحمل X-Idempotency-Key (ApiClient.idempotencyKey).
//  • التزامن المتفائل: expectedRevision من آخر قراءة + reviewedAt.
//  • الأثمان fixed8 ('1200.00000000')، الإحداثيات 7 خانات، zoneCode
//    [A-Z0-9][A-Z0-9_-]{0,39}، clientBatchId [A-Za-z0-9_-]{8,128}.
// ============================================================
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/network/endpoints.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

/// ألوان الهوية الثابتة للبوابة (نفس نظام _kBrand في واجهة المتجر).
const Color _kRoyal = Color(0xFF2563EB);
const LinearGradient _kHeaderGrad = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFF1E3A8A), _kRoyal],
);

class ProviderPortal extends StatefulWidget {
  const ProviderPortal({super.key});

  @override
  State<ProviderPortal> createState() => _ProviderPortalState();
}

class _ProviderPortalState extends State<ProviderPortal> {
  List<Map<String, dynamic>> _workspaces = [];
  bool _loading = true;
  String? _error;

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
      final res = await ApiClient.instance.get(Endpoints.registryWorkspaces);
      final list = (res['ok'] == true && res['workspaces'] is List)
          ? (res['workspaces'] as List).whereType<Map>().map((w) => Map<String, dynamic>.from(w)).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _workspaces = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل مساحات العمل — تأكد من اتصال الخادم';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: A2Z.surfaceOf(context),
      body: RefreshIndicator(
        onRefresh: () async {
          await app.refresh();
          await _load();
        },
        child: _loading
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: const [A2ZSkeletonList(count: 4)],
              )
            : _error != null
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      EmptyState(icon: '⚠', title: 'تعذر التحميل', sub: '$_error'),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                    ],
                  )
                : _workspaces.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(24),
                        children: [
                          EmptyState(
                            icon: '',
                            title: 'لا توجد مساحات عمل معتمدة',
                            sub: 'سجّل شبكتك أو غرفة توصيلك من شاشة الأنشطة وانتظر اعتماد الإدارة',
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 32),
                        children: [
                          ..._workspaces.map((w) => _WorkspaceCard(workspace: w)),
                          const SizedBox(height: 8),
                          _TrustNote(),
                        ],
                      ),
      ),
    );
  }
}

// ============================================================
// بطاقة مساحة عمل واحدة — رأس متدرج + حالة + إجراءات ذهبية
// ============================================================
String _shortDate(dynamic v) {
  final s = (v ?? '').toString();
  return s.length > 10 ? s.substring(0, 10) : s;
}

class _WorkspaceCard extends StatelessWidget {
  final Map<String, dynamic> workspace;
  const _WorkspaceCard({required this.workspace});

  bool get isWifi => workspace['kind'] == 'WIFI_NETWORK';

  String get _statusLabel => switch (workspace['status']) {
        'CONFIGURED_INACTIVE' => 'مهيأة — بانتظار تفعيل الإدارة',
        'CONFIGURATION_UNVERIFIED' => 'تهيئة غير متطابقة — راجع الإدارة',
        _ => 'معتمدة — لم تُهيَّ بعد',
      };

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final name = (workspace['companyName'] ?? '') as String;
    final draftState = (workspace['draftState'] ?? 'NONE') as String;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------- الرأس المتدرج ----------
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            decoration: const BoxDecoration(gradient: _kHeaderGrad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const PortalSwitchPill(),
                    Row(
                      children: [
                        IconButton(
                          tooltip: app.isNight ? 'الوضع الفاتح' : 'الوضع الليلي',
                          icon: Icon(
                            app.isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                            color: Colors.white,
                            size: 20,
                          ),
                          onPressed: app.toggleTheme,
                        ),
                        IconButton(
                          tooltip: 'تحديث',
                          icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                          onPressed: () async {
                            await app.refresh();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  style: const TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isWifi ? 'شبكة واي فاي — لوحة إدارة المزود' : 'غرفة توصيل — لوحة إدارة المزود',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _statusLabel,
                    style: const TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ---------- بيانات التسجيل ----------
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InfoRow(icon: Icons.person_rounded, label: 'جهة التواصل', value: '${workspace['contactName'] ?? ''} • ${workspace['phone'] ?? ''}'),
                _InfoRow(icon: Icons.location_on_rounded, label: 'المدينة', value: '${workspace['city'] ?? ''}${workspace['area'] != null && (workspace['area'] as String).isNotEmpty ? ' — ${workspace['area']}' : ''}'),
                _InfoRow(
                  icon: Icons.edit_note_rounded,
                  label: 'مسودة مساحة العمل',
                  value: switch (draftState) {
                    'SAVED' => 'محفوظة — آخر تحديث ${_shortDate(workspace['draft']?['updatedAt'])}',
                    'STALE_REVIEW' => 'متقادمة بعد مراجعة الإدارة — أعد حفظها',
                    _ => 'لم تُنشأ بعد',
                  },
                ),
                const SizedBox(height: 12),
                if (isWifi) ..._wifiActions(context, workspace),
                if (!isWifi) ..._deliveryActions(context, workspace),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _wifiActions(BuildContext context, Map<String, dynamic> w) {
    return [
      _ActionGrid(actions: [
        _GoldAction(icon: Icons.edit_note_rounded, label: 'مسودة مساحة العمل', onTap: () => _push(context, ProviderDraftScreen(workspace: w))),
        _GoldAction(icon: Icons.groups_rounded, label: 'فريق العمل', onTap: () => _push(context, ProviderTeamScreen(workspace: w))),
        _GoldAction(icon: Icons.wifi_rounded, label: 'باقات الشبكة', onTap: () => _push(context, WifiCatalogScreen(workspace: w))),
        _GoldAction(icon: Icons.credit_card_rounded, label: 'دفعات البطاقات', onTap: () => _push(context, WifiStockScreen(workspace: w))),
        _GoldAction(icon: Icons.fact_check_rounded, label: 'مراجعة الجاهزية', onTap: () => _push(context, WifiReadinessScreen(workspace: w))),
        _GoldAction(icon: Icons.account_balance_rounded, label: 'حساب التسوية', onTap: () => _push(context, WifiFulfillmentScreen(workspace: w))),
      ]),
    ];
  }

  List<Widget> _deliveryActions(BuildContext context, Map<String, dynamic> w) {
    return [
      _ActionGrid(actions: [
        _GoldAction(icon: Icons.edit_note_rounded, label: 'مسودة مساحة العمل', onTap: () => _push(context, ProviderDraftScreen(workspace: w))),
        _GoldAction(icon: Icons.groups_rounded, label: 'فريق العمل', onTap: () => _push(context, ProviderTeamScreen(workspace: w))),
        _GoldAction(icon: Icons.map_rounded, label: 'مناطق التغطية والتسعير', onTap: () => _push(context, DeliveryZonesScreen(workspace: w))),
        _GoldAction(icon: Icons.schedule_rounded, label: 'جدول الكباتن', onTap: () => _push(context, DeliveryRosterScreen(workspace: w))),
        _GoldAction(icon: Icons.fact_check_rounded, label: 'مراجعة الجاهزية', onTap: () => _push(context, DeliveryReadinessScreen(workspace: w))),
      ]),
    ];
  }

  static void _push(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: A2Z.ink3Of(context)),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkOf(context)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionGrid extends StatelessWidget {
  final List<_GoldAction> actions;
  const _ActionGrid({required this.actions});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < actions.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(child: actions[i]),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < actions.length ? actions[i + 1] : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _GoldAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _GoldAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF8E7).withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFEAB308).withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: const Color(0xFFB45309)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrustNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 20, color: A2Z.infoOf(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'هذه اللوحة للتخطيط والتجهيز: الباقات والمخزون والمناطق والجاهزية كلها مسودات تحت مراجعة الإدارة. تفعيل الخدمة وأي عملية مالية بيد الإدارة حصراً بعد التحقق.',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 11, height: 1.6, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// أدوات مشتركة للشاشات الفرعية
// ============================================================
String _idemKey() {
  final r = Random();
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(24, (i) => chars[r.nextInt(chars.length)]).join();
}

/// تحويل إدخال المستخدم الرقمي إلى fixed8 المطلوب من الخادم ('1200.00000000').
String? _fixed8(String raw) {
  final t = raw.trim().replaceAll(',', '.');
  final v = double.tryParse(t);
  if (v == null || v < 0) return null;
  // خانتان كحد أقصى للكسر من المستخدم؛ الباقي أصفار حتى 8 خانات.
  final s = v.toStringAsFixed(8);
  if (double.parse(s) != v) return null;
  return s;
}

/// إحداثي بسبع خانات عشرية ('15.3694210') — أو null عند الإدخال غير الصالح.
String? _coord7(String raw, double max) {
  final t = raw.trim();
  final v = double.tryParse(t);
  if (v == null || v < -max || v > max) return null;
  return v.toStringAsFixed(7);
}

/// موحّد قراءة/كتابة سلسلة /api/registry مع توست موحد للأخطاء.
class RegistryApi {
  static Future<Map<String, dynamic>> get(String path, Map<String, String> query) async {
    final qs = query.entries.where((e) => e.value.isNotEmpty).map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
    return ApiClient.instance.get(qs.isEmpty ? path : '$path?$qs');
  }

  static Future<Map<String, dynamic>> post(String path, Map<String, dynamic> data) async {
    return ApiClient.instance.post(path, data: data, idempotencyKey: _idemKey());
  }

  /// رسالة خطأ عربية موحدة من استجابة الخادم.
  static String errOf(Map<String, dynamic> res) => (res['error'] ?? res['message'] ?? 'تعذرت العملية').toString();
}

/// حقل نصي موحد بنمط البوابة.
class _Field extends StatefulWidget {
  final String label;
  final String? hint;
  final String initial;
  final int maxLines;
  final IconData? icon;
  final ValueChanged<String>? onChanged;
  const _Field({required this.label, this.hint, this.initial = '', this.maxLines = 1, this.icon, this.onChanged});

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late final TextEditingController c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        maxLines: widget.maxLines,
        onChanged: widget.onChanged,
        style: const TextStyle(fontFamily: 'A2Z', fontSize: 13),
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          prefixIcon: widget.icon != null ? Icon(widget.icon, size: 19, color: A2Z.ink3Of(context)) : null,
          alignLabelWithHint: widget.maxLines > 1,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
          isDense: true,
        ),
      ),
    );
  }
}

/// شريط حالة بحقيقة العملية (نجاح/فشل) + زر تحديث.
class _OpBar extends StatelessWidget {
  final String message;
  final bool error;
  const _OpBar({required this.message, required this.error});

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: error ? A2Z.destructiveOf(context).withValues(alpha: 0.10) : A2Z.okSoftOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: error ? A2Z.destructiveOf(context).withValues(alpha: 0.4) : A2Z.okOf(context).withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.check_circle_rounded, size: 18, color: error ? A2Z.destructiveOf(context) : A2Z.okOf(context)),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w600, color: error ? A2Z.destructiveOf(context) : A2Z.okOf(context)))),
        ],
      ),
    );
  }
}

/// غلاف شاشة فرعية موحد: AppBar + جسم قابل للتحديث.
class _SubScreen extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Future<void> Function() onReload;
  final List<Widget> children;
  final bool loading;
  const _SubScreen({required this.title, this.subtitle, required this.onReload, required this.children, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: A2Z.surfaceOf(context),
      appBar: A2ZAppBar(title: title, subtitle: subtitle),
      body: RefreshIndicator(
        onRefresh: onReload,
        child: loading
            ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: const [A2ZSkeletonList(count: 4)])
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                children: children,
              ),
      ),
    );
  }
}

// ============================================================
// (١) مسودة مساحة العمل — workspace-draft
// ============================================================
class ProviderDraftScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const ProviderDraftScreen({super.key, required this.workspace});

  @override
  State<ProviderDraftScreen> createState() => _ProviderDraftScreenState();
}

class _ProviderDraftScreenState extends State<ProviderDraftScreen> {
  final _contactName = TextEditingController();
  final _contactPhone = TextEditingController();
  final _coverage = TextEditingController();
  final _hours = TextEditingController();
  bool _saving = false;
  String _msg = '';
  bool _err = false;

  Map<String, dynamic>? _draft;

  @override
  void initState() {
    super.initState();
    final d = widget.workspace['draft'] as Map?;
    _draft = d == null ? null : Map<String, dynamic>.from(d);
    _contactName.text = (d?['contactName'] ?? widget.workspace['contactName'] ?? '').toString();
    _contactPhone.text = (d?['contactPhone'] ?? widget.workspace['phone'] ?? '').toString();
    _coverage.text = (d?['coverageDescription'] ?? '').toString();
    _hours.text = (d?['operatingHours'] ?? '').toString();
  }

  @override
  void dispose() {
    _contactName.dispose();
    _contactPhone.dispose();
    _coverage.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final phone = _contactPhone.text.trim();
    if (!RegExp(r'^\d{4,15}$').hasMatch(phone)) {
      setState(() { _msg = 'هاتف التواصل يجب أن يكون أرقاماً (4-15)'; _err = true; });
      return;
    }
    setState(() { _saving = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.post(Endpoints.registryWorkspaceDraftSave, {
        'registrationId': widget.workspace['registrationId'],
        'reviewedAt': widget.workspace['reviewedAt'],
        'expectedRevision': _draft?['revision'] ?? 0,
        'contactName': _contactName.text.trim(),
        'contactPhone': phone,
        'coverageDescription': _coverage.text.trim().isEmpty ? null : _coverage.text.trim(),
        'operatingHours': _hours.text.trim().isEmpty ? null : _hours.text.trim(),
      });
      if (!mounted) return;
      if (res['ok'] == true) {
        final d = res['draft'] as Map?;
        _draft = d == null ? _draft : Map<String, dynamic>.from(d);
        setState(() { _saving = false; _msg = 'تم حفظ المسودة'; _err = false; });
      } else {
        setState(() { _saving = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _saving = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SubScreen(
      title: 'مسودة مساحة العمل',
      subtitle: 'تخطيط بيانات ${widget.workspace['companyName']} — لا تغيّر الهوية المعتمدة',
      onReload: () async {},
      children: [
        _OpBar(message: _msg, error: _err),
        _Field(label: 'اسم جهة التواصل', icon: Icons.person_rounded, initial: _contactName.text, onChanged: (v) => _contactName.text = v),
        _Field(label: 'هاتف التواصل', hint: '4-15 رقماً', icon: Icons.phone_rounded, initial: _contactPhone.text, onChanged: (v) => _contactPhone.text = v),
        _Field(label: 'وصف التغطية', hint: 'النطاق الجغرافي وما يغطيه نشاطك', maxLines: 3, initial: _coverage.text, onChanged: (v) => _coverage.text = v),
        _Field(label: 'ساعات العمل', hint: 'مثال: 8ص - 10م، السبت-الخميس', initial: _hours.text, onChanged: (v) => _hours.text = v),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: _kRoyal,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          ),
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)) : const Icon(Icons.save_rounded),
          label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ المسودة', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

// ============================================================
// (٢) فريق العمل — دعوة/تغيير دور/إلغاء
// ============================================================
class ProviderTeamScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const ProviderTeamScreen({super.key, required this.workspace});

  @override
  State<ProviderTeamScreen> createState() => _ProviderTeamScreenState();
}

class _ProviderTeamScreenState extends State<ProviderTeamScreen> {
  List<Map<String, dynamic>> _members = [];
  List<String> _roles = [];
  bool _loading = true;
  String _msg = '';
  bool _err = false;
  String? _registrationReviewedAt;

  final _phoneCtrl = TextEditingController();
  String? _inviteRole;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.get(Endpoints.registryTeam, {
        'registrationId': '${widget.workspace['registrationId']}',
      });
      if (!mounted) return;
      if (res['ok'] == true) {
        _registrationReviewedAt = res['reviewedAt']?.toString();
        _roles = ((res['allowedRoles'] as List?) ?? const []).map((r) => r.toString()).toList();
        _members = ((res['memberships'] as List?) ?? const []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _invite() async {
    if (_loading) return;
    final phone = _phoneCtrl.text.trim();
    if (!RegExp(r'^\d{4,15}$').hasMatch(phone) || _inviteRole == null) {
      setState(() { _msg = 'أدخل هاتف العضو واختر الدور'; _err = true; });
      return;
    }
    setState(() { _msg = ''; _err = false; });
    final res = await RegistryApi.post(Endpoints.registryTeamInvite, {
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': _registrationReviewedAt ?? widget.workspace['reviewedAt'],
      'staffPhone': phone,
      'role': _inviteRole,
      'expectedRevision': 0,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      _phoneCtrl.clear();
      setState(() { _msg = 'تم إرسال الدعوة — يصل إشعار للعضو للقبول'; _err = false; });
      await _load();
    } else {
      setState(() { _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  Future<void> _changeRole(Map<String, dynamic> m, String role) async {
    final res = await RegistryApi.post(Endpoints.registryTeamChangeRole, {
      'membershipId': m['id'],
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': _registrationReviewedAt ?? widget.workspace['reviewedAt'],
      'expectedRevision': m['revision'],
      'role': role,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() { _msg = 'تم تغيير الدور'; _err = false; });
      await _load();
    } else {
      setState(() { _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  Future<void> _revoke(Map<String, dynamic> m) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'إلغاء عضوية ${m['phoneHint'] ?? ''}؟',
      message: 'يفقد العضو صلاحياته في مساحة العمل فوراً.',
      confirmLabel: 'إلغاء العضوية',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.person_remove_rounded,
    );
    if (!ok || !mounted) return;
    final res = await RegistryApi.post(Endpoints.registryTeamRevoke, {
      'membershipId': m['id'],
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': _registrationReviewedAt ?? widget.workspace['reviewedAt'],
      'expectedRevision': m['revision'],
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() { _msg = 'تم إلغاء العضوية'; _err = false; });
      await _load();
    } else {
      setState(() { _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  String _roleLabel(String r) => switch (r) {
        'MANAGER' => 'مدير',
        'FINANCE_READ' => 'قراءة مالية',
        'DISPATCHER' => 'مرسل طلبات',
        'DRIVER' => 'كابتن',
        'WIFI_CATALOG' => 'كتالوج الشبكة',
        'WIFI_STOCK' => 'مخزون البطاقات',
        _ => r,
      };

  @override
  Widget build(BuildContext context) {
    return _SubScreen(
      title: 'فريق العمل',
      subtitle: 'دعوة الطاقم وإدارة أدوار ${widget.workspace['companyName']}',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        // ---------- نموذج الدعوة ----------
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('دعوة عضو جديد', style: TextStyle(fontFamily: 'A2Z', fontSize: 13, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
                const SizedBox(height: 8),
                _Field(label: 'هاتف العضو', hint: 'حساب عميل موثق', icon: Icons.phone_rounded, onChanged: (v) => _phoneCtrl.text = v),
                DropdownButtonFormField<String>(
                  initialValue: _inviteRole,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(13),
                  decoration: InputDecoration(labelText: 'الدور', border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)), isDense: true),
                  items: [for (final r in _roles) DropdownMenuItem(value: r, child: Text(_roleLabel(r), style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5)))],
                  onChanged: (v) => setState(() => _inviteRole = v),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _invite,
                  icon: const Icon(Icons.person_add_rounded, size: 18),
                  label: const Text('إرسال الدعوة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kRoyal,
                    side: BorderSide(color: _kRoyal.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_members.isEmpty)
          EmptyState(icon: '', title: 'لا أعضاء بعد', sub: 'ادعُ طاقمك — كل دور يُسجَّل ويُراجَع')
        else
          for (final m in _members)
            _MemberTile(
              member: m,
              roleLabel: _roleLabel,
              roles: _roles,
              onChangeRole: (r) => _changeRole(m, r),
              onRevoke: () => _revoke(m),
            ),
        const SizedBox(height: 6),
        Text(
          'الأدوار انتماء وتخطيط — الصلاحيات التشغيلية تمنحها الإدارة بعد التفعيل.',
          style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  final Map<String, dynamic> member;
  final String Function(String) roleLabel;
  final List<String> roles;
  final ValueChanged<String> onChangeRole;
  final VoidCallback onRevoke;
  const _MemberTile({required this.member, required this.roleLabel, required this.roles, required this.onChangeRole, required this.onRevoke});

  @override
  Widget build(BuildContext context) {
    final status = (member['status'] ?? '') as String;
    final caps = (member['capabilities'] as Map?) ?? const {};
    final current = member['approvalCurrent'] == true;
    final (color, statusLabel) = switch (status) {
      'ACCEPTED' => (A2Z.okOf(context), 'عضو'),
      'INVITED' => (A2Z.warnOf(context), 'بانتظار القبول'),
      'DECLINED' => (A2Z.ink3Of(context), 'رفض الدعوة'),
      'REVOKED' => (A2Z.ink3Of(context), 'ملغاة'),
      _ => (A2Z.ink3Of(context), status),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: current ? A2Z.lineOf(context) : A2Z.lineOf(context).withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.person_rounded, size: 18, color: A2Z.ink3Of(context)),
              const SizedBox(width: 6),
              Expanded(child: Text('${member['phoneHint'] ?? ''}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Text(statusLabel, style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w700, color: color)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: (member['role'] ?? '') as String,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(11),
                  decoration: InputDecoration(
                    labelText: 'الدور',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: [for (final r in roles) DropdownMenuItem(value: r, child: Text(roleLabel(r), style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5)))],
                  onChanged: (caps['changeRole'] == true) ? (r) { if (r != null) onChangeRole(r); } : null,
                ),
              ),
              if (caps['revoke'] == true) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'إلغاء العضوية',
                  onPressed: onRevoke,
                  icon: Icon(Icons.person_remove_rounded, size: 20, color: A2Z.destructiveOf(context)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// (٣) كتالوج باقات الشبكة (واي فاي)
// ============================================================
class WifiCatalogScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const WifiCatalogScreen({super.key, required this.workspace});

  @override
  State<WifiCatalogScreen> createState() => _WifiCatalogScreenState();
}

class _WifiCatalogScreenState extends State<WifiCatalogScreen> {
  List<Map<String, dynamic>> _plans = [];
  bool _loading = true;
  String? _reviewedAt;
  String _msg = '';
  bool _err = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.get(Endpoints.registryWifiCatalog, {'registrationId': '${widget.workspace['registrationId']}'});
      if (!mounted) return;
      if (res['ok'] == true) {
        _reviewedAt = res['reviewedAt']?.toString();
        _plans = ((res['plans'] as List?) ?? const []).whereType<Map>().map((p) => Map<String, dynamic>.from(p)).toList();
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _openForm([Map<String, dynamic>? plan]) async {
    await showModalBottomSheet(
      barrierLabel: 'إغلاق',
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _WifiPlanSheet(workspace: widget.workspace, plan: plan, reviewedAt: _reviewedAt, onSaved: _load),
    );
  }

  Future<void> _disable(Map<String, dynamic> plan) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'تعطيل الباقة «${plan['name']}»؟',
      message: 'تتعطل مسودة الباقة فوراً؛ لا تُلمس دفعات البطاقات المستوردة سابقاً.',
      confirmLabel: 'تعطيل',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.block_rounded,
    );
    if (!ok || !mounted) return;
    final res = await RegistryApi.post(Endpoints.registryWifiPlanDisable, {
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': _reviewedAt ?? widget.workspace['reviewedAt'],
      'planId': plan['id'],
      'expectedRevision': plan['revision'],
    });
    if (!mounted) return;
    setState(() { _msg = res['ok'] == true ? 'تم تعطيل الباقة' : RegistryApi.errOf(res); _err = res['ok'] != true; });
    if (res['ok'] == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return _SubScreen(
      title: 'باقات الشبكة',
      subtitle: 'كتالوج مسودة — يُراجع ضمن الجاهزية قبل أي بيع',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _openForm(null),
                style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(Icons.add_rounded),
                label: const Text('باقة جديدة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_plans.isEmpty)
          EmptyState(icon: '', title: 'لا باقات بعد', sub: 'أنشئ باقات شبكتك (مدة + بيانات + سعر) ثم اربط دفعات البطاقات بها')
        else
          for (final p in _plans)
            Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: (p['draftEnabled'] == true) ? _kRoyal.withValues(alpha: 0.4) : A2Z.lineOf(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('${p['sku']} — ${p['name']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                      if (p['reviewCurrent'] != true)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Tooltip(message: 'أُنشئت قبل آخر مراجعة اعتماد — أعد حفظها لتحديثها', child: Icon(Icons.history_rounded, size: 15, color: A2Z.warnOf(context))),
                        ),
                      IconButton(tooltip: 'تعديل الباقة', icon: Icon(Icons.edit_rounded, size: 18, color: _kRoyal), onPressed: () => _openForm(p)),
                      if (p['draftEnabled'] == true)
                        IconButton(tooltip: 'تعطيل الباقة', icon: Icon(Icons.block_rounded, size: 18, color: A2Z.destructiveOf(context)), onPressed: () => _disable(p)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_fmtPrice(p['price'])} ${p['currency']} • ${_allowanceLabel(p['durationMode'], p['durationMinutes'], 'يوم')} • ${_allowanceLabel(p['dataMode'], p['dataMegabytes'], 'ميجابايت')}',
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkSoftOf(context)),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  String _fmtPrice(dynamic v) {
    final f = double.tryParse('$v') ?? 0;
    // UX: عرض ر.ي متسق مع بقية التطبيق بدل الصيغة الخام
    return f.toStringAsFixed(f == f.roundToDouble() ? 0 : 2);
  }

  String _allowanceLabel(String? mode, dynamic value, String unit) {
    if (mode != 'LIMITED') return mode == 'UNLIMITED' ? 'غير محدودة' : 'غير محدد';
    final n = (num.tryParse('$value') ?? 0);
    if (unit == 'يوم') {
      // الدقائق الخادمية تُعرض أياماً (جزء اليوم يقرب لرقم مفهوم)
      final d = n / 1440;
      final days = d == d.roundToDouble() ? d.round() : double.parse(d.toStringAsFixed(1));
      return '$days يوم';
    }
    return '$n $unit';
  }
}

class _WifiPlanSheet extends StatefulWidget {
  final Map<String, dynamic> workspace;
  final Map<String, dynamic>? plan;
  final String? reviewedAt;
  final Future<void> Function() onSaved;
  const _WifiPlanSheet({required this.workspace, this.plan, required this.reviewedAt, required this.onSaved});

  @override
  State<_WifiPlanSheet> createState() => _WifiPlanSheetState();
}

class _WifiPlanSheetState extends State<_WifiPlanSheet> {
  late final TextEditingController _sku;
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _duration;
  late final TextEditingController _data;
  String _currency = 'YER';
  bool _durationUnlimited = false;
  bool _dataUnlimited = false;
  bool _saving = false;
  String _msg = '';
  bool _err = false;

  static const _currencies = ['YER', 'SAR', 'USD'];

  @override
  void initState() {
    super.initState();
    final p = widget.plan;
    _sku = TextEditingController(text: p?['sku']?.toString() ?? '');
    _name = TextEditingController(text: p?['name']?.toString() ?? '');
    _price = TextEditingController(text: p == null ? '' : (double.tryParse(p['price'].toString()) ?? 0).toStringAsFixed(2));
    _duration = TextEditingController(
        text: p == null
            ? ''
            : ((p['durationMinutes'] as num?) ?? 0) > 0
                ? (((p['durationMinutes'] as num) / 1440).toStringAsFixed(((p['durationMinutes'] as num) % 1440 == 0) ? 0 : 1))
                : '');
    _data = TextEditingController(text: p?['dataMegabytes']?.toString() ?? '');
    _currency = p?['currency']?.toString() ?? 'YER';
    _durationUnlimited = p != null && p['durationMode'] == 'UNLIMITED';
    _dataUnlimited = p != null && p['dataMode'] == 'UNLIMITED';
  }

  @override
  void dispose() {
    _sku.dispose();
    _name.dispose();
    _price.dispose();
    _duration.dispose();
    _data.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final sku = _sku.text.trim();
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$').hasMatch(sku)) {
      setState(() { _msg = 'رمز الباقة: حروف/أرقام إنجليزية وشرطات (حتى 32)'; _err = true; });
      return;
    }
    final price = _fixed8(_price.text);
    if (price == null || double.parse(price) <= 0) {
      setState(() { _msg = 'أدخل سعراً صحيحاً أكبر من صفر'; _err = true; });
      return;
    }
    int? durationMinutes;
    if (!_durationUnlimited) {
      // v16.52.2 (UX): المدة بالأيام لغة المستخدم — التحويل للدقائق هنا (عقد الخادم)
      final days = double.tryParse(_duration.text.trim().replaceAll(',', '.'));
      if (days == null || days <= 0 || days > 365) {
        setState(() { _msg = 'المدة بالأيام (من جزء يوم إلى 365) أو اختر غير محدودة'; _err = true; });
        return;
      }
      durationMinutes = (days * 1440).round();
      if (durationMinutes < 1 || durationMinutes > 525600) {
        setState(() { _msg = 'المدة خارج النطاق المسموح'; _err = true; });
        return;
      }
    }
    int? dataMegabytes;
    if (!_dataUnlimited) {
      dataMegabytes = int.tryParse(_data.text.trim());
      if (dataMegabytes == null || dataMegabytes < 1 || dataMegabytes > 10485760) {
        setState(() { _msg = 'حجم البيانات بالميجابايت (1 - 10485760) أو اختر غير محدود'; _err = true; });
        return;
      }
    }
    setState(() { _saving = true; _msg = ''; _err = false; });
    final res = await RegistryApi.post(Endpoints.registryWifiPlanSave, {
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': widget.reviewedAt ?? widget.workspace['reviewedAt'],
      'expectedRevision': widget.plan?['revision'] ?? 0,
      if (widget.plan != null) 'planId': widget.plan!['id'],
      'sku': sku,
      'name': _name.text.trim(),
      'currency': _currency,
      'price': price,
      'durationMode': _durationUnlimited ? 'UNLIMITED' : 'LIMITED',
      'durationMinutes': durationMinutes,
      'dataMode': _dataUnlimited ? 'UNLIMITED' : 'LIMITED',
      'dataMegabytes': dataMegabytes,
      'draftEnabled': true,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      Navigator.pop(context);
      await widget.onSaved();
    } else {
      setState(() { _saving = false; _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.plan == null ? 'باقة شبكة جديدة' : 'تعديل الباقة ${widget.plan!['sku']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _OpBar(message: _msg, error: _err),
            _Field(label: 'رمز الباقة (SKU)', hint: 'مثال: GOLD-30D', onChanged: (v) => _sku.text = v),
            _Field(label: 'اسم الباقة', hint: 'مثال: باقة الشهر الذهبي', onChanged: (v) => _name.text = v),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setState(() => _currency = v ?? 'YER'),
              decoration: InputDecoration(labelText: 'العملة', border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)), isDense: true),
            ),
            const SizedBox(height: 10),
            _Field(label: 'السعر', hint: 'مثال: 3500', onChanged: (v) => _price.text = v),
            SwitchListTile(
              dense: true,
              title: const Text('مدة غير محدودة', style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5)),
              value: _durationUnlimited,
              onChanged: (v) => setState(() => _durationUnlimited = v),
            ),
            if (!_durationUnlimited) _Field(label: 'المدة (دقيقة)', hint: 'مثال: 43200 = شهر', onChanged: (v) => _duration.text = v),
            SwitchListTile(
              dense: true,
              title: const Text('بيانات غير محدودة', style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5)),
              value: _dataUnlimited,
              onChanged: (v) => setState(() => _dataUnlimited = v),
            ),
            if (!_dataUnlimited) _Field(label: 'حجم البيانات (ميجابايت)', hint: 'مثال: 51200 = 50GB', onChanged: (v) => _data.text = v),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
              icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)) : const Icon(Icons.save_rounded),
              label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ الباقة', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// (٤) دفعات بطاقات الشبكة (واي فاي) — استيراد/إلغاء
// ============================================================
class WifiStockScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const WifiStockScreen({super.key, required this.workspace});

  @override
  State<WifiStockScreen> createState() => _WifiStockScreenState();
}

class _WifiStockScreenState extends State<WifiStockScreen> {
  List<Map<String, dynamic>> _plans = [];
  String? _reviewedAt;
  Map<String, dynamic>? _selectedPlan;
  List<Map<String, dynamic>> _batches = [];
  bool _loading = true;
  bool _importAvailable = false;
  String? _importBlockReason;
  String _msg = '';
  bool _err = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final cat = await RegistryApi.get(Endpoints.registryWifiCatalog, {'registrationId': '${widget.workspace['registrationId']}'});
      if (!mounted) return;
      if (cat['ok'] != true) {
        setState(() { _loading = false; _msg = RegistryApi.errOf(cat); _err = true; });
        return;
      }
      _reviewedAt = cat['reviewedAt']?.toString();
      _plans = ((cat['plans'] as List?) ?? const []).whereType<Map>().map((p) => Map<String, dynamic>.from(p)).toList();
      _selectedPlan ??= _plans.where((p) => p['draftEnabled'] == true).firstOrNull;
      await _loadBatches();
      if (!mounted) return;
      setState(() { _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _loadBatches() async {
    if (_selectedPlan == null) return;
    final res = await RegistryApi.get(Endpoints.registryWifiStockBatches, {
      'registrationId': '${widget.workspace['registrationId']}',
      'planId': '${_selectedPlan!['id']}',
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      _batches = ((res['batches'] as List?) ?? const []).whereType<Map>().map((b) => Map<String, dynamic>.from(b)).toList();
      _importAvailable = res['importAvailable'] == true;
      _importBlockReason = res['importBlockReason']?.toString();
    } else {
      _batches = [];
      _importAvailable = false;
      _importBlockReason = RegistryApi.errOf(res);
    }
  }

  Future<void> _openImport() async {
    if (_selectedPlan == null) return;
    await showModalBottomSheet(
      barrierLabel: 'إغلاق',
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _WifiImportSheet(workspace: widget.workspace, plan: _selectedPlan!, reviewedAt: _reviewedAt, onSaved: _loadBatches),
    );
  }

  Future<void> _revokeBatch(Map<String, dynamic> b) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'إتلاف دفعة «${b['clientBatchId']}»؟',
      message: 'تُتلف بيانات ${b['tokenCount']} بطاقة نهائياً — لا يمكن التراجع.',
      confirmLabel: 'إتلاف نهائي',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_forever_rounded,
    );
    if (!ok || !mounted || _selectedPlan == null) return;
    final res = await RegistryApi.post(Endpoints.registryWifiStockRevoke, {
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': _reviewedAt ?? widget.workspace['reviewedAt'],
      'planId': _selectedPlan!['id'],
      'planRevision': _selectedPlan!['revision'],
      'currentPlanRevision': _selectedPlan!['revision'],
      'batchId': b['id'],
      'expectedRevision': b['revision'],
      'expectedTokenCount': b['tokenCount'],
      'confirm': true,
    });
    if (!mounted) return;
    setState(() { _msg = res['ok'] == true ? 'تم إتلاف الدفعة' : RegistryApi.errOf(res); _err = res['ok'] != true; });
    if (res['ok'] == true) await _loadBatches();
  }

  @override
  Widget build(BuildContext context) {
    return _SubScreen(
      title: 'دفعات البطاقات',
      subtitle: 'تُشفَّر بيانات البطاقات فور وصولها ولا تُعرض مرة أخرى',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        if (_plans.isEmpty)
          EmptyState(icon: '', title: 'لا باقات', sub: 'أنشئ باقة أولاً من شاشة «باقات الشبكة» ثم اربط الدفعات بها')
        else ...[
          DropdownButtonFormField<String>(
            initialValue: _selectedPlan?['id']?.toString(),
            isExpanded: true,
            borderRadius: BorderRadius.circular(13),
            decoration: InputDecoration(labelText: 'الباقة', border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)), isDense: true),
            items: [for (final p in _plans) DropdownMenuItem(value: p['id'].toString(), child: Text('${p['sku']} — ${p['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'A2Z', fontSize: 12)))],
            onChanged: (v) async {
              setState(() => _selectedPlan = _plans.firstWhere((p) => p['id'].toString() == v));
              await _loadBatches();
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 10),
          if (_importAvailable)
            FilledButton.icon(
              onPressed: _openImport,
              style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              icon: const Icon(Icons.add_card_rounded),
              label: const Text('استيراد دفعة بطاقات', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
            )
          else if (_importBlockReason != null)
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 17, color: A2Z.warnOf(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_importBlockReason!, style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.warnOf(context)))),
                ],
              ),
            ),
          const SizedBox(height: 10),
          if (_batches.isEmpty)
            EmptyState(icon: '', title: 'لا دفعات لهذه الباقة', sub: 'استورد بطاقات الكروت (كود واحد لكل سطر) لتشحن المخزون')
          else
            for (final b in _batches)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(color: A2Z.surfaceOf(context), borderRadius: BorderRadius.circular(13), border: Border.all(color: A2Z.lineOf(context))),
                child: Row(
                  children: [
                    Icon(Icons.credit_card_rounded, size: 18, color: _kRoyal),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${b['clientBatchId']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w700)),
                          Text('${b['tokenCount']} بطاقة • مراجعة ${(b['revision'] ?? 1)}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context))),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إتلاف الدفعة',
                      onPressed: () => _revokeBatch(b),
                      icon: Icon(Icons.delete_forever_rounded, size: 20, color: A2Z.destructiveOf(context)),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

class _WifiImportSheet extends StatefulWidget {
  final Map<String, dynamic> workspace;
  final Map<String, dynamic> plan;
  final String? reviewedAt;
  final Future<void> Function() onSaved;
  const _WifiImportSheet({required this.workspace, required this.plan, required this.reviewedAt, required this.onSaved});

  @override
  State<_WifiImportSheet> createState() => _WifiImportSheetState();
}

class _WifiImportSheetState extends State<_WifiImportSheet> {
  final _codes = TextEditingController();
  final _batchId = TextEditingController();
  bool _saving = false;
  String _msg = '';
  bool _err = false;

  @override
  void dispose() {
    _codes.dispose();
    _batchId.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final codes = _codes.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (codes.isEmpty || codes.length > 100) {
      setState(() { _msg = 'أدخل من بطاقة إلى 100 بطاقة — كود لكل سطر'; _err = true; });
      return;
    }
    for (final c in codes) {
      if (!RegExp(r'^[\x21-\x7e]{1,128}$').hasMatch(c)) {
        setState(() { _msg = 'البطاقة «$c» تحتوي محارف غير صالحة (رموز ASCII مطبوعة فقط)'; _err = true; });
        return;
      }
    }
    var batchId = _batchId.text.trim();
    if (batchId.isEmpty || !RegExp(r'^[A-Za-z0-9_-]{8,128}$').hasMatch(batchId)) {
      batchId = 'batch${DateTime.now().millisecondsSinceEpoch}';
    }
    setState(() { _saving = true; _msg = ''; _err = false; });
    final res = await RegistryApi.post(Endpoints.registryWifiStockImport, {
      'registrationId': widget.workspace['registrationId'],
      'reviewedAt': widget.reviewedAt ?? widget.workspace['reviewedAt'],
      'planId': widget.plan['id'],
      'planRevision': widget.plan['revision'],
      'clientBatchId': batchId,
      'tokens': [for (final c in codes) {'kind': 'CODE', 'code': c, 'username': null, 'password': null}],
      'confirm': true,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      Navigator.pop(context);
      await widget.onSaved();
    } else {
      setState(() { _saving = false; _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('استيراد دفعة — ${widget.plan['sku']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('كود البطاقة لكل سطر (حتى 100). تُشفَّر فور الاستيراد ولا تظهر مرة أخرى.', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context))),
            const SizedBox(height: 10),
            _OpBar(message: _msg, error: _err),
            _Field(label: 'معرف الدفعة (اختياري)', hint: 'أو يولَّد تلقائياً', onChanged: (v) => _batchId.text = v),
            TextField(
              controller: _codes,
              maxLines: 6,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: InputDecoration(
                labelText: 'أكواد البطاقات — كود لكل سطر',
                hintText: 'CARD-1029384756\nCARD-5647382910',
                alignLabelWithHint: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
              icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)) : const Icon(Icons.enhanced_encryption_rounded),
              label: Text(_saving ? 'جارٍ الاستيراد والتشفير…' : 'استيراد وتشفير', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// (٥) مراجعة جاهزية الشبكة (واي فاي)
// ============================================================
class WifiReadinessScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const WifiReadinessScreen({super.key, required this.workspace});

  @override
  State<WifiReadinessScreen> createState() => _WifiReadinessScreenState();
}

class _WifiReadinessScreenState extends State<WifiReadinessScreen> {
  Map<String, dynamic>? _view;
  bool _loading = true;
  String _msg = '';
  bool _err = false;

  final _evidenceRef = TextEditingController();
  final _evidenceSha = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _evidenceRef.dispose();
    _evidenceSha.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.get(Endpoints.registryWifiReadiness, {'registrationId': '${widget.workspace['registrationId']}'});
      if (!mounted) return;
      if (res['ok'] == true) {
        _view = Map<String, dynamic>.from(res);
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _submit() async {
    final ref = _evidenceRef.text.trim();
    final sha = _evidenceSha.text.trim();
    if (ref.isEmpty || sha.isEmpty) {
      setState(() { _msg = 'أدخل مرجع مستند الدليل وبصمته (SHA-256) — الإدارة تُقرّ بمراجعتهما'; _err = true; });
      return;
    }
    final v = _view;
    if (v == null) return;
    final latest = (v['latestReview'] as Map?)?['id'];
    final res = await RegistryApi.post(Endpoints.registryWifiReadinessSubmit, {
      'registrationId': widget.workspace['registrationId'],
      'registrationReviewedAt': v['registrationReviewedAt'],
      'configurationHash': v['configurationHash'],
      'evidenceRef': ref,
      'evidenceSha256': sha,
      'expectedPreviousReviewId': latest,
      'confirm': true,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() { _msg = 'أُرسلت التهيئة للمراجعة — تتابع الإدارة اعتمادها'; _err = false; });
      await _load();
    } else {
      setState(() { _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    final blockers = ((v?['blockers'] as List?) ?? const []).map((b) => b.toString()).toList();
    final latest = v?['latestReview'] as Map?;
    final submitAvailable = v?['submitAvailable'] == true;
    return _SubScreen(
      title: 'مراجعة جاهزية الشبكة',
      subtitle: 'لقطة الكتالوج والمخزون تُقدَّم مع مستند دليل للإدارة',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        if (blockers.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(13)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('قبل التقديم — أكمل:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                const SizedBox(height: 5),
                for (final b in blockers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• ${_blockerLabel(b)}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.warnOf(context))),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (latest != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: latest['configurationApproved'] == true ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.lineOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('آخر طلب مراجعة #${latest['sequence']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  switch (latest['status']?.toString()) {
                    'APPROVED' => 'معتمد من الإدارة ✓',
                    'REJECTED' => 'مرفوض — ${latest['reviewNote'] ?? 'راجع ملاحظة الإدارة'}',
                    _ => 'قيد المراجعة',
                  },
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: latest['status'] == 'APPROVED' ? A2Z.okOf(context) : latest['status'] == 'REJECTED' ? A2Z.destructiveOf(context) : A2Z.inkSoftOf(context)),
                ),
              ],
            ),
          ),
        if (submitAvailable) ...[
          _Field(label: 'مرجع مستند الدليل (Evidence Ref)', hint: 'معرف مرجعي لمستند محفوظ عندك', icon: Icons.link_rounded, onChanged: (x) => _evidenceRef.text = x),
          _Field(label: 'بصمة المستند (SHA-256)', hint: '64 حرفاً سادس عشرياً', icon: Icons.fingerprint_rounded, onChanged: (x) => _evidenceSha.text = x),
          FilledButton.icon(
            onPressed: _submit,
            style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('تقديم التهيئة للمراجعة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
          ),
        ] else if (v != null)
          Text(
            v['configurationApproved'] == true ? 'التهيئة الحالية معتمدة — أضف تغييراً (باقة/دفعة) لتقديم مراجعة جديدة.' : 'أكمل المتطلبات أعلاه ثم أعد المحاولة.',
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context))),
      ],
    );
  }

  String _blockerLabel(String b) => switch (b) {
        'OWNER_KYC_REQUIRED' => 'توثيق هويتك (KYC) مطلوب',
        'REGISTRATION_REVIEW_NOT_INDEPENDENT' => 'مراجعة التسجيل غير مستقلة — راجع الإدارة',
        'POSITIVE_PLAN_PRICE_REQUIRED' => 'باقة واحدة بسعر موجب على الأقل',
        'KNOWN_PLAN_TERMS_REQUIRED' => 'مدة أو حجم بيانات معلوم لكل باقة',
        'CURRENT_STOCK_REQUIRED' => 'مخزون حالي (دفعة بطاقة فعالة) مطلوب',
        'ENCRYPTION_KEY_NOT_CONFIGURED' => 'مفتاح تشفير البطاقات غير مهيأ عند الإدارة',
        _ => b,
      };
}

// ============================================================
// (٦) حساب تسوية الشبكة (واي فاي)
// ============================================================
class WifiFulfillmentScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const WifiFulfillmentScreen({super.key, required this.workspace});

  @override
  State<WifiFulfillmentScreen> createState() => _WifiFulfillmentScreenState();
}

class _WifiFulfillmentScreenState extends State<WifiFulfillmentScreen> {
  Map<String, dynamic>? _view;
  Map<String, dynamic>? _readiness;
  bool _loading = true;
  String _msg = '';
  bool _err = false;
  String? _selectedCandidate;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final ful = await RegistryApi.get(Endpoints.registryWifiFulfillment, {'registrationId': '${widget.workspace['registrationId']}'});
      Map<String, dynamic>? readiness;
      if (ful['ok'] == true) {
        try {
          final r = await RegistryApi.get(Endpoints.registryWifiReadiness, {'registrationId': '${widget.workspace['registrationId']}'});
          if (r['ok'] == true) readiness = Map<String, dynamic>.from(r);
        } catch (_) {}
      }
      if (!mounted) return;
      if (ful['ok'] == true) {
        _view = Map<String, dynamic>.from(ful);
        _readiness = readiness;
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(ful); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _propose() async {
    final v = _view;
    final r = _readiness;
    if (v == null || r == null || _selectedCandidate == null) return;
    final latest = (r['latestReview'] as Map?) ?? const {};
    if (latest['status'] != 'APPROVED') {
      setState(() { _msg = 'لازم اعتماد الجاهزية أولاً من شاشة «مراجعة الجاهزية»'; _err = true; });
      return;
    }
    final candidates = (v['candidates'] as List?) ?? const [];
    final Map? cand = candidates.whereType<Map>().where((c) => (c['scope'] as Map?)?['walletId']?.toString() == _selectedCandidate).firstOrNull;
    if (cand == null) return;
    final res = await RegistryApi.post(Endpoints.registryWifiFulfillmentPropose, {
      'registrationId': widget.workspace['registrationId'],
      'registrationReviewedAt': v['registrationReviewedAt'],
      'readinessReviewId': latest['id'],
      'configurationHash': latest['configurationHash'] ?? r['configurationHash'],
      'readinessSnapshotHash': latest['snapshotHash'],
      'settlementWalletId': (cand['scope'] as Map)['walletId'],
      'settlementPocketId': (cand['scope'] as Map)['pocketId'],
      'settlementScopeHash': cand['settlementScopeHash'],
      'expectedPreviousCheckId': (v['latestCheck'] as Map?)?['id'],
      'confirm': true,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() { _msg = 'قُدِّم حساب التسوية — تتحقق الإدارة من سلامة الأظرفة المشفرة'; _err = false; });
      await _load();
    } else {
      setState(() { _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    final blockers = ((v?['blockers'] as List?) ?? const []).map((b) => b.toString()).toList();
    final candidates = ((v?['candidates'] as List?) ?? const []).whereType<Map>().toList();
    final latestCheck = v?['latestCheck'] as Map?;
    return _SubScreen(
      title: 'حساب التسوية',
      subtitle: 'ربط مبيعات البطاقات بمحفظة مركز تاجر — تحقق الإدارة إلزامي',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        if (blockers.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(13)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('حالة السلسلة:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                const SizedBox(height: 5),
                for (final b in blockers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• ${_blockerLabel(b)}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.warnOf(context))),
                  ),
              ],
            ),
          ),
        ],
        if (latestCheck != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: v?['settlementScopeVerified'] == true ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.lineOf(context)),
            ),
            child: Text(
              'آخر اقتراح #${latestCheck['sequence']} — ${latestCheck['status'] == 'VERIFIED' ? 'متحقق من الإدارة ✓' : 'قيد التحقق'}',
              style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        if (v?['proposeAvailable'] == true && candidates.isNotEmpty) ...[
          Text('اختر محفظة مركز التاجر (نفس الاسم والعملة والمدينة):', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _selectedCandidate,
            onChanged: (x) => setState(() => _selectedCandidate = x),
            child: Column(
              children: [
                for (final c in candidates)
                  RadioListTile<String>(
                    dense: true,
                    value: ((c['scope'] as Map)['walletId'] ?? '').toString(),
                    title: Text('${(c['scope'] as Map)['merchantName']} — ${(c['scope'] as Map)['currency']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5)),
                    subtitle: Text('جيب 1 • ${(c['scope'] as Map)['pocketNumber']}', style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context))),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: _selectedCandidate == null ? null : _propose,
            style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            icon: const Icon(Icons.account_balance_rounded),
            label: const Text('تقديم حساب التسوية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
          ),
        ] else if (v != null)
          Text('لا حساب استلام مطابق حالياً — يلزم فتح «مركز تاجر» باسم شبكتك نفسه وعملتها من بوابة التاجر (انضم بنشاطك → مركز تاجر) ثم يظهر هنا تلقائياً.', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context))),
      ],
    );
  }

  String _blockerLabel(String b) => switch (b) {
        'CURRENT_READINESS_APPROVAL_REQUIRED' => 'اعتماد الجاهزية الحالية مطلوب أولاً',
        'SINGLE_CURRENCY_SETTLEMENT_REQUIRED' => 'توحيد عملة الباقات والجيب مطلوب',
        'MATCHING_MERCHANT_SETTLEMENT_ACCOUNT_REQUIRED' => 'لا حساب استلام مطابقاً — افتح مركز تاجر بنفس اسم الشبكة وعملتها أولاً',
        'OWNER_SETTLEMENT_PROPOSAL_REQUIRED' => 'لم يُقدَّم حساب تسوية بعد',
        'SETTLEMENT_PROPOSAL_STALE' => 'الاقتراح متقادم بعد تغير الجاهزية — أعد التقديم',
        'SEALED_STOCK_VERIFICATION_REQUIRED' => 'بانتظار تحقق الإدارة من الأظرفة المشفرة',
        'SEALED_STOCK_CHANGED_OR_INVALID' => 'تغير المخزون المشفّر — أعد التقديم',
        _ => b,
      };
}

// ============================================================
// (٧) مناطق التغطية والتسعير (توصيل)
// ============================================================
class DeliveryZonesScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const DeliveryZonesScreen({super.key, required this.workspace});

  @override
  State<DeliveryZonesScreen> createState() => _DeliveryZonesScreenState();
}

class _DeliveryZonesScreenState extends State<DeliveryZonesScreen> {
  Map<String, dynamic>? _setup;
  bool _loading = true;
  String _msg = '';
  bool _err = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.get(Endpoints.registryDeliverySetup, {'registrationId': '${widget.workspace['registrationId']}'});
      if (!mounted) return;
      if (res['ok'] == true) {
        _setup = Map<String, dynamic>.from(res);
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _openForm([Map<String, dynamic>? zone]) async {
    final officeId = _setup?['officeId']?.toString() ?? (widget.workspace['office'] as Map?)?['id']?.toString();
    if (officeId == null) {
      setState(() { _msg = 'لم تُهيَّأ غرفة التوصيل بعد — أنشئ الإدارة مكتبك أولاً'; _err = true; });
      return;
    }
    await showModalBottomSheet(
      barrierLabel: 'إغلاق',
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ZoneSheet(workspace: widget.workspace, officeId: officeId, setup: _setup, zone: zone, onSaved: _load),
    );
  }

  Future<void> _disable(Map<String, dynamic> z) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'تعطيل منطقة «${z['city']}»؟',
      message: 'تُستثنى المنطقة من التخطيط؛ يمكن إنشاؤها من جديد بمراجعة مستقلة.',
      confirmLabel: 'تعطيل',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.block_rounded,
    );
    if (!ok || !mounted) return;
    final res = await RegistryApi.post(Endpoints.registryDeliveryZoneDisable, {
      'registrationId': widget.workspace['registrationId'],
      'officeId': _setup!['officeId'],
      'reviewedAt': _setup!['reviewedAt'],
      'zoneId': z['id'],
      'expectedRevision': 1,
    });
    if (!mounted) return;
    setState(() { _msg = res['ok'] == true ? 'تم تعطيل المنطقة' : RegistryApi.errOf(res); _err = res['ok'] != true; });
    if (res['ok'] == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final zones = ((_setup?['zones'] as List?) ?? const []).whereType<Map>().map((z) => Map<String, dynamic>.from(z)).toList();
    return _SubScreen(
      title: 'مناطق التغطية والتسعير',
      subtitle: 'مسودات تسعير لكل منطقة — تعتمدها الإدارة ضمن الجاهزية',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        FilledButton.icon(
          onPressed: () => _openForm(null),
          style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          icon: const Icon(Icons.add_location_alt_rounded),
          label: const Text('منطقة جديدة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 10),
        if (zones.isEmpty)
          EmptyState(icon: '', title: 'لا مناطق بعد', sub: 'حدّد كل مدينة/حي برمز وإحداثيات ورسوم ومدة تسليم')
        else
          for (final z in zones)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: (z['draftEnabled'] ?? z['status'] == 'DRAFT') == true ? _kRoyal.withValues(alpha: 0.4) : A2Z.lineOf(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('${z['zoneCode']} — ${z['city']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700))),
                      IconButton(tooltip: 'تعديل المنطقة', icon: Icon(Icons.edit_rounded, size: 18, color: _kRoyal), onPressed: () => _openForm(z)),
                      IconButton(tooltip: 'تعطيل المنطقة', icon: Icon(Icons.block_rounded, size: 18, color: A2Z.destructiveOf(context)), onPressed: () => _disable(z)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${z['subarea'] ?? ''} • رسوم ${(double.tryParse('${z['fee']}') ?? 0).toStringAsFixed(2)} ${z['currency']} • ${z['etaMinMinutes']}-${z['etaMaxMinutes']} دقيقة',
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkSoftOf(context)),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _ZoneSheet extends StatefulWidget {
  final Map<String, dynamic> workspace;
  final String officeId;
  final Map<String, dynamic>? setup;
  final Map<String, dynamic>? zone;
  final Future<void> Function() onSaved;
  const _ZoneSheet({required this.workspace, required this.officeId, this.setup, this.zone, required this.onSaved});

  @override
  State<_ZoneSheet> createState() => _ZoneSheetState();
}

class _ZoneSheetState extends State<_ZoneSheet> {
  late final TextEditingController _zoneCode;
  late final TextEditingController _city;
  late final TextEditingController _subarea;
  late final TextEditingController _lat;
  late final TextEditingController _lng;
  late final TextEditingController _radius;
  late final TextEditingController _fee;
  late final TextEditingController _etaMin;
  late final TextEditingController _etaMax;
  String _currency = 'YER';
  bool _saving = false;
  String _msg = '';
  bool _err = false;

  static const _currencies = ['YER', 'SAR', 'USD'];

  @override
  void initState() {
    super.initState();
    final z = widget.zone;
    _zoneCode = TextEditingController(text: z?['zoneCode']?.toString() ?? '');
    _city = TextEditingController(text: z?['city']?.toString() ?? '');
    _subarea = TextEditingController(text: z?['subarea']?.toString() ?? '');
    _lat = TextEditingController(text: z?['centerLat']?.toString() ?? '15.3694210');
    _lng = TextEditingController(text: z?['centerLng']?.toString() ?? '44.1910060');
    _radius = TextEditingController(text: z?['radiusKm']?.toString() ?? '5.000');
    _fee = TextEditingController(text: z == null ? '' : (double.tryParse(z['fee'].toString()) ?? 0).toStringAsFixed(2));
    _etaMin = TextEditingController(text: z?['etaMinMinutes']?.toString() ?? '25');
    _etaMax = TextEditingController(text: z?['etaMaxMinutes']?.toString() ?? '45');
    _currency = z?['currency']?.toString() ?? 'YER';
  }

  @override
  void dispose() {
    _zoneCode.dispose();
    _city.dispose();
    _subarea.dispose();
    _lat.dispose();
    _lng.dispose();
    _radius.dispose();
    _fee.dispose();
    _etaMin.dispose();
    _etaMax.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,39}$').hasMatch(_zoneCode.text.trim())) {
      setState(() { _msg = 'رمز المنطقة: حروف لاتينية كبيرة وأرقام (حتى 40) — مثل ADEN-1'; _err = true; });
      return;
    }
    if (_city.text.trim().isEmpty) {
      setState(() { _msg = 'أدخل اسم المدينة'; _err = true; });
      return;
    }
    final fee = _fixed8(_fee.text);
    if (fee == null) {
      setState(() { _msg = 'أدخل رسوماً صحيحة'; _err = true; });
      return;
    }
    final lat = _coord7(_lat.text, 90);
    final lng = _coord7(_lng.text, 180);
    if (lat == null || lng == null) {
      setState(() { _msg = 'إحداثيات غير صالحة (خط عرض ±90 / طول ±180)'; _err = true; });
      return;
    }
    final radiusRaw = _radius.text.trim();
    if (!RegExp(r'^(0|[1-9]\d{0,2})(\.\d{1,3})?$').hasMatch(radiusRaw) || double.parse(radiusRaw) < 0.001 || double.parse(radiusRaw) > 200) {
      setState(() { _msg = 'نصف القطر بين 0.001 و200 كم'; _err = true; });
      return;
    }
    final radius = double.parse(radiusRaw).toStringAsFixed(3);
    final min = int.tryParse(_etaMin.text.trim());
    final max = int.tryParse(_etaMax.text.trim());
    if (min == null || max == null || min < 1 || max < min || max > 1440) {
      setState(() { _msg = 'مدة التسليم: دقيقتان صحيحتان، 1-1440، والحد الأدنى لا يتجاوز الأقصى'; _err = true; });
      return;
    }
    setState(() { _saving = true; _msg = ''; _err = false; });
    final res = await RegistryApi.post(Endpoints.registryDeliveryZoneSave, {
      'registrationId': widget.workspace['registrationId'],
      'officeId': widget.officeId,
      'reviewedAt': widget.setup?['reviewedAt'] ?? (widget.workspace['office'] as Map?)?['registrationReviewedAt'] ?? widget.setup?['contract']?['reviewedAt'],
      'expectedRevision': widget.zone?['revision'] ?? 0,
      if (widget.zone != null) 'zoneId': widget.zone!['id'],
      'zoneCode': _zoneCode.text.trim(),
      'city': _city.text.trim(),
      'subarea': _subarea.text.trim().isEmpty ? null : _subarea.text.trim(),
      'centerLat': lat,
      'centerLng': lng,
      'radiusKm': radius,
      'currency': _currency,
      'fee': fee,
      'etaMinMinutes': min,
      'etaMaxMinutes': max,
      'draftEnabled': true,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      Navigator.pop(context);
      await widget.onSaved();
    } else {
      setState(() { _saving = false; _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.zone == null ? 'منطقة تغطية جديدة' : 'تعديل ${widget.zone!['zoneCode']}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _OpBar(message: _msg, error: _err),
            _Field(label: 'رمز المنطقة', hint: 'مثال: ADEN-1', onChanged: (v) => _zoneCode.text = v),
            _Field(label: 'المدينة', onChanged: (v) => _city.text = v),
            _Field(label: 'الحي/المنطقة الفرعية (اختياري)', onChanged: (v) => _subarea.text = v),
            Row(
              children: [
                Expanded(child: _Field(label: 'خط العرض', onChanged: (v) => _lat.text = v)),
                const SizedBox(width: 8),
                Expanded(child: _Field(label: 'خط الطول', onChanged: (v) => _lng.text = v)),
              ],
            ),
            _Field(label: 'نصف القطر (كم)', hint: '0.001 - 200', onChanged: (v) => _radius.text = v),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setState(() => _currency = v ?? 'YER'),
              decoration: InputDecoration(labelText: 'العملة', border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)), isDense: true),
            ),
            const SizedBox(height: 10),
            _Field(label: 'رسوم التوصيل', hint: 'مثال: 1200', onChanged: (v) => _fee.text = v),
            Row(
              children: [
                Expanded(child: _Field(label: 'أدنى مدة (دقيقة)', onChanged: (v) => _etaMin.text = v)),
                const SizedBox(width: 8),
                Expanded(child: _Field(label: 'أقصى مدة (دقيقة)', onChanged: (v) => _etaMax.text = v)),
              ],
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
              icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)) : const Icon(Icons.save_rounded),
              label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ المنطقة', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// (٨) جدول الكباتن (توصيل)
// ============================================================
class DeliveryRosterScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const DeliveryRosterScreen({super.key, required this.workspace});

  @override
  State<DeliveryRosterScreen> createState() => _DeliveryRosterScreenState();
}

class _DeliveryRosterScreenState extends State<DeliveryRosterScreen> {
  Map<String, dynamic>? _setup;
  bool _loading = true;
  String _msg = '';
  bool _err = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.get(Endpoints.registryDeliverySetup, {'registrationId': '${widget.workspace['registrationId']}'});
      if (!mounted) return;
      if (res['ok'] == true) {
        _setup = Map<String, dynamic>.from(res);
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _toggle(Map<dynamic, dynamic>? roster, Map<String, dynamic> driver, bool available) async {
    final res = await RegistryApi.post(Endpoints.registryDeliveryRosterSave, {
      'registrationId': widget.workspace['registrationId'],
      'officeId': _setup!['officeId'],
      'reviewedAt': _setup!['reviewedAt'],
      if (roster != null && roster.isNotEmpty) 'rosterId': roster['id'],
      'membershipId': driver['membershipId'],
      'membershipRevision': driver['membershipRevision'],
      'draftAvailable': available,
      'draftEnabled': true,
    });
    if (!mounted) return;
    setState(() { _msg = res['ok'] == true ? (available ? 'الكابتن متاح في المسودة' : 'أُوقف الكابتن في المسودة') : RegistryApi.errOf(res); _err = res['ok'] != true; });
    if (res['ok'] == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final roster = ((_setup?['roster'] as List?) ?? const []).whereType<Map>().toList();
    final drivers = ((_setup?['eligibleDrivers'] as List?) ?? const []).whereType<Map>().map((d) => Map<String, dynamic>.from(d)).toList();
    final byMembership = <dynamic, Map<dynamic, dynamic>>{for (final r in roster) (r['membershipId'] ?? ''): r};
    return _SubScreen(
      title: 'جدول الكباتن',
      subtitle: 'إشراك كباتن فريقك (دور DRIVER مقبول) في مسودة التخطيط',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        if (drivers.isEmpty)
          EmptyState(icon: '', title: 'لا كباتن مؤهلين', sub: 'ادعُ الكباتن من شاشة «فريق العمل» بدور «كابتن» وبعد قبولهم يظهرون هنا')
        else
          for (final d in drivers)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: A2Z.surfaceOf(context), borderRadius: BorderRadius.circular(13), border: Border.all(color: A2Z.lineOf(context))),
              child: Row(
                children: [
                  Icon(Icons.two_wheeler_rounded, size: 19, color: _kRoyal),
                  const SizedBox(width: 8),
                  Expanded(child: Text('كابتن ${d['phoneHint'] ?? ''}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700))),
                  Switch(
                    value: byMembership[d['membershipId']]?['draftAvailable'] == true,
                    onChanged: (v) => _toggle(byMembership[d['membershipId']], d, v),
                    activeThumbColor: _kRoyal,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

// ============================================================
// (٩) مراجعة جاهزية غرفة التوصيل
// ============================================================
class DeliveryReadinessScreen extends StatefulWidget {
  final Map<String, dynamic> workspace;
  const DeliveryReadinessScreen({super.key, required this.workspace});

  @override
  State<DeliveryReadinessScreen> createState() => _DeliveryReadinessScreenState();
}

class _DeliveryReadinessScreenState extends State<DeliveryReadinessScreen> {
  Map<String, dynamic>? _view;
  bool _loading = true;
  String _msg = '';
  bool _err = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _msg = ''; _err = false; });
    try {
      final res = await RegistryApi.get(Endpoints.registryDeliveryReadiness, {'registrationId': '${widget.workspace['registrationId']}'});
      if (!mounted) return;
      if (res['ok'] == true) {
        _view = Map<String, dynamic>.from(res);
        setState(() { _loading = false; });
      } else {
        setState(() { _loading = false; _msg = RegistryApi.errOf(res); _err = true; });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _msg = 'تعذر الاتصال بالخادم'; _err = true; });
    }
  }

  Future<void> _submit() async {
    final v = _view;
    if (v == null) return;
    final res = await RegistryApi.post(Endpoints.registryDeliveryReadinessSubmit, {
      'registrationId': widget.workspace['registrationId'],
      'officeId': v['officeId'] ?? (widget.workspace['office'] as Map?)?['id'],
      'registrationReviewedAt': v['registrationReviewedAt'],
      'snapshotHash': v['snapshotHash'],
      'confirm': true,
    });
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() { _msg = 'أُرسلت لقطة التخطيط للمراجعة — تتابع الإدارة اعتمادها'; _err = false; });
      await _load();
    } else {
      setState(() { _msg = RegistryApi.errOf(res); _err = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    final blockers = ((v?['blockers'] as List?) ?? const []).map((b) => b.toString()).toList();
    final current = v?['currentReview'] as Map?;
    final submitAvailable = v?['submitAvailable'] == true;
    return _SubScreen(
      title: 'مراجعة الجاهزية',
      subtitle: 'لقطة كاملة (مناطق + جدول كباتن) تُرسل للإدارة للاعتماد',
      onReload: _load,
      loading: _loading,
      children: [
        _OpBar(message: _msg, error: _err),
        if (blockers.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(13)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('قبل التقديم — أكمل:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                const SizedBox(height: 5),
                for (final b in blockers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• ${_blockerLabel(b)}', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.warnOf(context))),
                  ),
              ],
            ),
          ),
        ],
        if (current != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: current['status'] == 'APPROVED' ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.lineOf(context)),
            ),
            child: Text(
              'المراجعة الحالية — ${current['status'] == 'APPROVED' ? 'معتمدة ✓' : current['status'] == 'REJECTED' ? 'مرفوضة — ${current['reviewNote'] ?? ''}' : 'قيد المراجعة'}',
              style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        if (submitAvailable)
          FilledButton.icon(
            onPressed: _submit,
            style: FilledButton.styleFrom(backgroundColor: _kRoyal, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            icon: const Icon(Icons.fact_check_rounded),
            label: const Text('تقديم لقطة التخطيط للمراجعة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
          )
        else if (v != null)
          Text(v['configurationApproved'] == true ? 'اللقطة الحالية معتمدة — أي تغيير في المناطق أو الجدول يتيح مراجعة جديدة.' : 'أكمل المتطلبات أعلاه ثم أعد المحاولة.', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context))),
      ],
    );
  }

  String _blockerLabel(String b) => switch (b) {
        'NO_ACTIVE_ZONES' => 'منطقة تغطية واحدة مفعلة على الأقل',
        'NO_ACTIVE_ROSTER' => 'كابتن واحد متاح في الجدول على الأقل',
        'OFFICE_NOT_LINKED' => 'ربط غرفة التوصيل بمكتبك (تنشئه الإدارة)',
        _ => b,
      };
}
