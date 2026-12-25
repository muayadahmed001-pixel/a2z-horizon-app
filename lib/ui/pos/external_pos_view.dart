// ============================================================
// A2Z HORIZON — إدارة نقاط البيع الخارجية (External POS v1)
// المرحلة A: تسجيل الاتصالات والمحطات والربط والتدوير والإبطال.
// المرحلة B: صلاحيات الفواتير (grant) وطلبات الفواتير من المحطات.
// المرحلة C: الدفع الداخلي التجريبي (sandbox) ومرتجعه الكامل.
// كل العمليات موقّعة بمراجعة ثم تأكيد بمفاتيح idempotency.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import 'market_tracked_location_view.dart' show CopyableBlock;
import '../common/server_ui_kit.dart';

/// شاشة إدارة نقاط البيع الخارجية: اتصالات/محطات • فواتير • مدفوعات
class ExternalPosView extends StatefulWidget {
  const ExternalPosView({super.key});
  @override
  State<ExternalPosView> createState() => _ExternalPosViewState();
}

class _ExternalPosViewState extends State<ExternalPosView> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 3, vsync: this);
  bool get hasSession => context.watch<AppState>().hasServerSession;

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'نقاط البيع الخارجية',
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'إدارة نقاط البيع الخارجية تتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : Column(children: [
              TabBar(
                controller: tabs,
                isScrollable: true,
                labelColor: A2Z.primaryOf(context),
                tabs: const [
                  Tab(icon: Icon(Icons.cable_rounded, size: 18), text: 'الاتصالات والمحطات'),
                  Tab(icon: Icon(Icons.receipt_long_outlined, size: 18), text: 'صلاحيات الفواتير'),
                  Tab(icon: Icon(Icons.payments_outlined, size: 18), text: 'المدفوعات الداخلية'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: tabs,
                  children: const [_EnrollmentTab(), _IntentsTab(), _PaymentsTab()],
                ),
              ),
            ]),
    );
  }
}

/// ---------- تبويب تسجيل الاتصالات والمحطات ----------
class _EnrollmentTab extends StatefulWidget {
  const _EnrollmentTab();
  @override
  State<_EnrollmentTab> createState() => _EnrollmentTabState();
}

class _EnrollmentTabState extends State<_EnrollmentTab> {
  final api = PosMarketApi.instance;
  // تسجيل اتصال
  final hqCtrl = TextEditingController();
  final swNameCtrl = TextEditingController();
  final swVerCtrl = TextEditingController();
  final installCtrl = TextEditingController();
  String? connReviewToken;
  // تسجيل محطة
  final connIdCtrl = TextEditingController();
  final branchCtrl = TextEditingController();
  final extTerminalCtrl = TextEditingController();
  String? terminalReviewToken;
  // ربط
  final pairTerminalCtrl = TextEditingController();
  final pairChallengeCtrl = TextEditingController();
  // استطلاعات
  final statusKeyCtrl = TextEditingController();
  final detailTerminalCtrl = TextEditingController();
  final terminalCredentialCtrl = TextEditingController();
  bool busy = false;
  String? error;
  List<Map<String, dynamic>> connections = [];
  Map<String, dynamic>? connReceipt;
  Map<String, dynamic>? terminalReceipt;
  Map<String, dynamic>? pairResult;
  Map<String, dynamic>? statusResult;
  Map<String, dynamic>? terminalDetail;
  Map<String, dynamic>? rotateReviewRes;
  Map<String, dynamic>? revoked;
  final Map<String, Map<String, dynamic>> connDetails = {};

  @override
  void dispose() {
    hqCtrl.dispose();
    swNameCtrl.dispose();
    swVerCtrl.dispose();
    installCtrl.dispose();
    connIdCtrl.dispose();
    branchCtrl.dispose();
    extTerminalCtrl.dispose();
    pairTerminalCtrl.dispose();
    pairChallengeCtrl.dispose();
    statusKeyCtrl.dispose();
    detailTerminalCtrl.dispose();
    terminalCredentialCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() => run(() async {
        final res = await api.externalConnections();
        setState(() => connections = serverRows(res['items']));
      });

  /// تفاصيل اتصال: المحطات المرتبطة (connection-detail)
  Future<void> loadConnectionDetail(String connectionId) => run(() async {
        final res = await api.externalConnectionDetail(connectionId);
        if (res['current'] is Map) {
          setState(() => connDetails[connectionId] = Map<String, dynamic>.from(res['current'] as Map)..['terminals'] = res['terminals']);
        }
      });

  Future<void> reviewConnection() => run(() async {
        final res = await api.connectionReview(
            hqWalletId: hqCtrl.text.trim(),
            softwareName: swNameCtrl.text.trim(),
            softwareVersion: swVerCtrl.text.trim(),
            externalInstallationId: installCtrl.text.trim());
        setState(() => connReviewToken = serverText(res, 'reviewToken'));
      });

  Future<void> createConnection() => run(() async {
        if (connReviewToken == null) throw Exception('ابدأ بمراجعة الاتصال أولاً');
        final key = newOperationKey();
        final res = await api.connectionCreate(
            hqWalletId: hqCtrl.text.trim(),
            softwareName: swNameCtrl.text.trim(),
            softwareVersion: swVerCtrl.text.trim(),
            externalInstallationId: installCtrl.text.trim(),
            reviewToken: connReviewToken!,
            idempotencyKey: key);
        setState(() => connReceipt = serverMap(res['receipt']));
        await load();
      });

  Future<void> reviewTerminal() => run(() async {
        final res = await api.terminalReview(
            connectionId: connIdCtrl.text.trim(),
            branchWalletId: branchCtrl.text.trim(),
            externalTerminalId: extTerminalCtrl.text.trim());
        setState(() => terminalReviewToken = serverText(res, 'reviewToken'));
      });

  Future<void> enrollTerminal() => run(() async {
        if (terminalReviewToken == null) throw Exception('ابدأ بمراجعة المحطة أولاً');
        final key = newOperationKey();
        final res = await api.terminalEnroll(
            connectionId: connIdCtrl.text.trim(),
            branchWalletId: branchCtrl.text.trim(),
            externalTerminalId: extTerminalCtrl.text.trim(),
            reviewToken: terminalReviewToken!,
            idempotencyKey: key);
        setState(() => terminalReceipt = serverMap(res['receipt']));
      });

  Future<void> revealChallenge(String terminalId) => run(() async {
        final res = await api.pairingChallenge(terminalId);
        setState(() {
          pairTerminalCtrl.text = terminalId;
          pairChallengeCtrl.text = serverText(res, 'pairingChallenge');
          pairResult = res;
        });
      });

  Future<void> doPair() => run(() async {
        final res = await api.pairTerminal(pairTerminalCtrl.text.trim(), pairChallengeCtrl.text.trim());
        setState(() => pairResult = res);
      });

  Future<void> doRotateReview(String terminalId) => run(() async {
        final res = await api.rotationReview(terminalId);
        if (mounted) setState(() => rotateReviewRes = res);
      });

  Future<void> doRotate(String terminalId, String reviewToken) => run(() async {
        final key = newOperationKey();
        final res = await api.rotateTerminal(terminalId: terminalId, reviewToken: reviewToken, idempotencyKey: key);
        setState(() {
          rotateReviewRes = null;
          terminalReceipt = serverMap(res['receipt']);
        });
      });

  Future<void> revokeTerminal(String terminalId) => run(() async {
        final key = newOperationKey();
        final res = await api.revokeTerminal(terminalId, key);
        if (mounted) setState(() => revoked = res);
        await load();
      });

  Future<void> revokeConnection(String connectionId) => run(() async {
        final key = newOperationKey();
        final res = await api.revokeConnection(connectionId, key);
        if (mounted) setState(() => revoked = res);
        await load();
      });

  Future<void> opStatus() => run(() async {
        final res = await api.externalOperationStatus(statusKeyCtrl.text.trim());
        setState(() => statusResult = res);
      });

  Future<void> terminalDetailOf() => run(() async {
        final res = await api.externalTerminalDetail(detailTerminalCtrl.text.trim());
        setState(() => terminalDetail = serverMap(res['current']));
      });

  Future<void> terminalStatusOf() => run(() async {
        final res = await api.externalTerminalStatus(terminalCredentialCtrl.text.trim());
        if (mounted) setState(() => terminalReceipt = Map<String, dynamic>.from(res));
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'اتصالات نقاط البيع الخارجية',
          icon: Icons.cable_rounded,
          subtitle: 'ربط عام اختباري (GENERIC) بين برنامج مركزك وفروع التاجر: مراجعة موقعة ← تسجيل بمفتاح عملية',
        ),
        const SizedBox(height: 12),
        ServerSecondaryButton(label: 'تحديث قائمة الاتصالات', icon: Icons.refresh, onPressed: busy ? null : load),
        const SizedBox(height: 10),
        if (connections.isEmpty && !busy && error == null)
          const ServerEmpty(title: 'لا اتصالات مسجلة بعد', sub: 'سجّل اتصال مركزك أولاً ثم أضف المحطات', icon: Icons.cable_outlined),
        ...connections.map((c) {
          final merged = {...c, ...?connDetails[serverText(c, 'id')]};
          return _ConnectionCard(
            connection: merged,
            busy: busy,
            onChallenge: (t) => revealChallenge(t),
            onRotate: (t) => doRotateReview(t),
            onRevokeTerminal: (t) => revokeTerminal(t),
            onRevokeConnection: () => revokeConnection(serverText(c, 'id')),
            onDetail: () => loadConnectionDetail(serverText(c, 'id')),
          );
        }),
        const SizedBox(height: 10),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'تسجيل اتصال جديد', icon: Icons.add_link_outlined, subtitle: 'بيانات مركز نشاطك + برنامج نقاط البيع الخارجي'),
            const SizedBox(height: 8),
            TextField(controller: hqCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف مركز النشاط (HQ Wallet ID)', prefixIcon: Icon(Icons.business_outlined))),
            const SizedBox(height: 8),
            TextField(controller: swNameCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'اسم برنامج نقاط البيع', prefixIcon: Icon(Icons.apps_outlined))),
            const SizedBox(height: 8),
            TextField(controller: swVerCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'إصدار البرنامج (مثل 1.0.3)', prefixIcon: Icon(Icons.numbers_outlined))),
            const SizedBox(height: 8),
            TextField(controller: installCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'مرجع التنصيب الخارجي (لاتيني/أرقام/._-)', prefixIcon: Icon(Icons.fingerprint))),
            const SizedBox(height: 10),
            if (connReviewToken != null) CopyableBlock(label: 'reviewToken (معاينة الاتصال)', text: connReviewToken!),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'مراجعة', icon: Icons.fact_check_outlined, onPressed: busy ? null : reviewConnection)),
              const SizedBox(width: 8),
              Expanded(child: ServerPrimaryButton(label: 'تسجيل الاتصال', icon: Icons.save_outlined, onPressed: busy || connReviewToken == null ? null : createConnection)),
            ]),
            if (connReceipt != null)
              ServerInfoRow(label: 'الاتصال المسجل', value: '${shortRef(serverText(connReceipt!, 'id'))} · ${serverText(connReceipt!, 'status')}', icon: Icons.link_outlined),
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'تسجيل محطة جديدة', icon: Icons.point_of_sale_outlined, subtitle: 'فرع تاجر مرتبط باتصالك + معرف المحطة الخارجي'),
            const SizedBox(height: 8),
            TextField(controller: connIdCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف الاتصال (Connection ID)', prefixIcon: Icon(Icons.link_outlined))),
            const SizedBox(height: 8),
            TextField(controller: branchCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف فرع التاجر', prefixIcon: Icon(Icons.store_outlined))),
            const SizedBox(height: 8),
            TextField(controller: extTerminalCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف المحطة الخارجي (لاتيني/أرقام/._-)', prefixIcon: Icon(Icons.fingerprint))),
            const SizedBox(height: 10),
            if (terminalReviewToken != null) CopyableBlock(label: 'reviewToken (معاينة المحطة)', text: terminalReviewToken!),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'مراجعة', icon: Icons.fact_check_outlined, onPressed: busy ? null : reviewTerminal)),
              const SizedBox(width: 8),
              Expanded(child: ServerPrimaryButton(label: 'تسجيل المحطة', icon: Icons.save_outlined, onPressed: busy || terminalReviewToken == null ? null : enrollTerminal)),
            ]),
            if (terminalReceipt != null) _TerminalStatusLine(terminal: terminalReceipt!),
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
          child: Column(children: [
            ServerSectionHeader(title: 'ربط المحطة بالدعوة', icon: Icons.phonelink_setup_rounded, subtitle: 'دعوة قصيرة الأجل من مالك المحطة ثم إتمام الربط بلا جلسة — الاعتماد يُعرض مرة واحدة فقط'),
            const SizedBox(height: 8),
            TextField(controller: pairTerminalCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف المحطة', prefixIcon: Icon(Icons.point_of_sale_outlined))),
            const SizedBox(height: 8),
            TextField(controller: pairChallengeCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'دعوة الربط (pairingChallenge)', prefixIcon: Icon(Icons.key_outlined))),
            const SizedBox(height: 10),
            ServerPrimaryButton(label: 'إتمام الربط من جهاز المحطة', icon: Icons.link_rounded, onPressed: busy ? null : doPair),
            if (pairResult != null) ...[
              if (pairResult!['terminalCredential'] != null)
                CopyableBlock(label: 'اعتماد المحطة (يُعرض مرة واحدة!)', text: serverText(pairResult!, 'terminalCredential')),
              if (pairResult!['terminal'] != null)
                _TerminalStatusLine(terminal: serverMap(pairResult!['terminal']) ?? const {}),
            ],
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'استطلاع إيصال عملية / تفاصيل محطة', icon: Icons.search_rounded, subtitle: 'استرجع إيصال تسجيل/إبطال/تدوير بمفتاح العملية، أو اعرض حالة محطة بمعرفها'),
            const SizedBox(height: 8),
            TextField(controller: statusKeyCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'مفتاح العملية', prefixIcon: Icon(Icons.vpn_key_outlined))),
            const SizedBox(height: 6),
            ServerSecondaryButton(label: 'استرجاع إيصال العملية', icon: Icons.receipt_outlined, onPressed: busy ? null : opStatus),
            if (statusResult != null)
              statusResult!['found'] == true
                  ? ServerNotice(error: false, message: 'عملية ${serverText(statusResult!, 'operation')} مكتملة — الاتصال ${shortRef(serverText(serverMap(statusResult!['receipt']) ?? const {}, 'id').isNotEmpty ? serverText(serverMap(statusResult!['receipt']) ?? const {}, 'id') : serverText(serverMap(statusResult!['receipt']) ?? const {}, 'connectionId'))}')
                  : const ServerEmpty(title: 'لا إيصال بهذا المفتاح', icon: Icons.search_off),
            const Divider(height: 18),
            TextField(controller: detailTerminalCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف المحطة', prefixIcon: Icon(Icons.point_of_sale_outlined))),
            const SizedBox(height: 6),
            ServerSecondaryButton(label: 'تفاصيل المحطة', icon: Icons.info_outline, onPressed: busy ? null : terminalDetailOf),
            if (terminalDetail != null) _TerminalStatusLine(terminal: terminalDetail!),
            const Divider(height: 18),
            TextField(controller: terminalCredentialCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'اعتماد المحطة (ExternalPOS id.version.raw)', prefixIcon: Icon(Icons.key_outlined))),
            const SizedBox(height: 6),
            ServerSecondaryButton(label: 'حالة المحطة من جهازها', icon: Icons.terminal_rounded, onPressed: busy ? null : terminalStatusOf),
            if (terminalReceipt != null) _TerminalStatusLine(terminal: terminalReceipt!),
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
      ],
    );
  }
}

/// سطر حالة محطة خارجية
class _TerminalStatusLine extends StatelessWidget {
  final Map<String, dynamic> terminal;
  const _TerminalStatusLine({required this.terminal});

  Color _color(BuildContext context, String status) => switch (status) {
        'PAIRING_PENDING' => A2Z.warnOf(context),
        'PAIRED_TEST_ONLY' => A2Z.okOf(context),
        'PAIRING_EXPIRED' => A2Z.ink3Of(context),
        'CREDENTIAL_EXPIRED' => A2Z.ink3Of(context),
        'REVOKED' => A2Z.destructiveOf(context),
        _ => A2Z.inkOf(context),
      };

  @override
  Widget build(BuildContext context) {
    final status = serverText(terminal, 'effectiveStatus').isEmpty ? serverText(terminal, 'status') : serverText(terminal, 'effectiveStatus');
    return Column(children: [
      ServerInfoRow(label: 'المحطة', value: '${shortRef(serverText(terminal, 'id'))} · ${serverText(terminal, 'externalTerminalId')}', icon: Icons.point_of_sale_outlined),
      ServerInfoRow(label: 'الحالة', value: status, valueColor: _color(context, status)),
      ServerInfoRow(label: 'الفرع', value: shortRef(serverText(terminal, 'branchWalletId'))),
      ServerInfoRow(label: 'إصدار الاعتماد', value: serverText(terminal, 'credentialVersion')),
      if (terminal['pairingExpiresAt'] != null) ServerInfoRow(label: 'تنتهي الدعوة', value: serverText(terminal, 'pairingExpiresAt')),
      if (terminal['credentialExpiresAt'] != null) ServerInfoRow(label: 'ينتهي الاعتماد', value: serverText(terminal, 'credentialExpiresAt')),
    ]);
  }
}

/// بطاقة اتصال مع محطاته
class _ConnectionCard extends StatelessWidget {
  final Map<String, dynamic> connection;
  final bool busy;
  final void Function(String terminalId) onChallenge;
  final void Function(String terminalId) onRotate;
  final void Function(String terminalId) onRevokeTerminal;
  final VoidCallback onRevokeConnection;
  final VoidCallback onDetail;
  const _ConnectionCard({
    required this.connection,
    required this.busy,
    required this.onChallenge,
    required this.onRotate,
    required this.onRevokeTerminal,
    required this.onRevokeConnection,
    required this.onDetail,
  });

  @override
  Widget build(BuildContext context) {
    final terminals = serverRows(connection['terminals']);
    final status = serverText(connection, 'effectiveStatus').isEmpty ? serverText(connection, 'status') : serverText(connection, 'effectiveStatus');
    final revoked = status == 'REVOKED';
    return ServerCard(
      borderColor: revoked ? A2Z.destructiveOf(context).withValues(alpha: 0.4) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.cable_rounded, size: 15, color: revoked ? A2Z.destructiveOf(context) : A2Z.primaryOf(context)),
          const SizedBox(width: 6),
          Expanded(child: Text(connection['merchantName']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)))),
          Text(status, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: revoked ? A2Z.destructiveOf(context) : A2Z.ink3Of(context))),
        ]),
        ServerInfoRow(label: 'الاتصال', value: shortRef(serverText(connection, 'id')), icon: Icons.tag),
        ServerInfoRow(label: 'البرنامج', value: '${serverText(connection, 'softwareName')} ${serverText(connection, 'softwareVersion')}'),
        ServerInfoRow(label: 'العملة/البلد', value: '${serverMoney(connection['currency'])} · ${serverText(connection, 'countryCode')}'),
        OutlinedButton.icon(
          onPressed: busy ? null : onDetail,
          icon: const Icon(Icons.list_alt_outlined, size: 15),
          label: const Text('عرض المحطات وتفاصيل الاتصال', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        ),
        if (terminals.isNotEmpty) ...[
          const Divider(height: 14),
          Text('المحطات (${terminals.length})', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
          const SizedBox(height: 4),
          for (final t in terminals) ...[
            _TerminalStatusLine(terminal: t),
            Wrap(spacing: 6, runSpacing: 6, children: [
              OutlinedButton.icon(
                onPressed: busy || revoked ? null : () => onChallenge(serverText(t, 'id')),
                icon: const Icon(Icons.phonelink_setup_outlined, size: 15),
                label: const Text('دعوة الربط', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
              OutlinedButton.icon(
                onPressed: busy || revoked ? null : () => onRotate(serverText(t, 'id')),
                icon: const Icon(Icons.autorenew_rounded, size: 15),
                label: const Text('تدوير', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                onPressed: busy || revoked ? null : () => onRevokeTerminal(serverText(t, 'id')),
                icon: const Icon(Icons.block_outlined, size: 15),
                label: const Text('إبطال المحطة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 8),
          ],
        ],
        if (!revoked)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
            onPressed: busy ? null : onRevokeConnection,
            icon: const Icon(Icons.link_off_rounded, size: 16),
            label: const Text('إبطال الاتصال وكل محطاته', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
      ]),
    );
  }
}

/// ---------- تبويب صلاحيات الفواتير (intents) ----------
class _IntentsTab extends StatefulWidget {
  const _IntentsTab();
  @override
  State<_IntentsTab> createState() => _IntentsTabState();
}

class _IntentsTabState extends State<_IntentsTab> {
  final api = PosMarketApi.instance;
  final grantTerminalCtrl = TextEditingController();
  String? grantReviewToken;
  Map<String, dynamic>? grantReceipt;
  String? intentCredential;
  // استطلاعات
  final grantIdCtrl = TextEditingController();
  final intentIdCtrl = TextEditingController();
  final previewCodeCtrl = TextEditingController();
  Map<String, dynamic>? grantStatusRes;
  Map<String, dynamic>? intentStatusRes;
  Map<String, dynamic>? previewRes;
  // طرف المحطة
  final credentialCtrl = TextEditingController();
  final termIntentCtrl = TextEditingController();
  final invRefCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  final currencyCtrl = TextEditingController(text: 'USD');
  Map<String, dynamic>? terminalRes;

  @override
  void dispose() {
    grantTerminalCtrl.dispose();
    grantIdCtrl.dispose();
    intentIdCtrl.dispose();
    previewCodeCtrl.dispose();
    credentialCtrl.dispose();
    termIntentCtrl.dispose();
    invRefCtrl.dispose();
    amountCtrl.dispose();
    currencyCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool busy = false;
  String? error;

  Future<void> grantReviewStep() => run(() async {
        final res = await api.grantReview(grantTerminalCtrl.text.trim());
        setState(() => grantReviewToken = serverText(res, 'reviewToken'));
      });

  Future<void> grantCreateStep() => run(() async {
        if (grantReviewToken == null) throw Exception('ابدأ بمراجعة الصلاحية أولاً');
        final key = newOperationKey();
        final res = await api.grantCreate(terminalId: grantTerminalCtrl.text.trim(), reviewToken: grantReviewToken!, idempotencyKey: key);
        setState(() {
          grantReceipt = serverMap(res['receipt']);
          intentCredential = res['intentCredential']?.toString();
          grantReviewToken = null;
        });
      });

  Future<void> grantStatusOf() => run(() async {
        final res = await api.grantStatus(grantIdCtrl.text.trim());
        setState(() => grantStatusRes = serverMap(res['receipt']));
      });

  Future<void> intentStatusOf() => run(() async {
        final res = await api.intentOwnerStatus(intentIdCtrl.text.trim());
        setState(() => intentStatusRes = serverMap(res['receipt']));
      });

  Future<void> revokeGrant() => run(() async {
        final key = newOperationKey();
        final res = await api.grantRevoke(grantIdCtrl.text.trim(), key);
        setState(() => grantStatusRes = serverMap(res['receipt']));
      });

  Future<void> revokeIntent() => run(() async {
        final key = newOperationKey();
        final res = await api.intentOwnerRevoke(intentIdCtrl.text.trim(), key);
        setState(() => intentStatusRes = serverMap(res['receipt']));
      });

  Future<void> customerPreviewOf() => run(() async {
        final res = await api.intentCustomerPreview(previewCodeCtrl.text.trim());
        setState(() => previewRes = serverMap(res['preview']));
      });

  Future<void> terminalStatusOf() => run(() async {
        final res = await api.intentTerminalStatus(termIntentCtrl.text.trim(), credentialCtrl.text.trim());
        setState(() => terminalRes = serverMap(res['receipt']));
      });

  Future<void> terminalPrepare() => run(() async {
        final amount = amountCtrl.text.trim();
    if (!RegExp(r'^(0|[1-9]\d{0,11})\.\d{8}$').hasMatch(amount)) throw Exception('المبلغ بصيغة ثابتة ثمانية منازل مثل 12.50000000');
        final key = newOperationKey();
        final res = await api.intentPrepare(
            intentCredential: credentialCtrl.text.trim(),
            externalInvoiceId: invRefCtrl.text.trim(),
            amount: amount,
            currency: currencyCtrl.text.trim().toUpperCase(),
            idempotencyKey: key);
        setState(() => terminalRes = res);
      });

  Future<void> terminalRevoke() => run(() async {
        final key = newOperationKey();
        final res = await api.intentTerminalRevoke(intentCredential: credentialCtrl.text.trim(), intentId: termIntentCtrl.text.trim(), idempotencyKey: key);
        setState(() => terminalRes = serverMap(res['receipt']));
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'صلاحيات فواتير المحطات الخارجية',
          icon: Icons.receipt_long_outlined,
          subtitle: 'اعتماد مستقل للمحطة (ExternalPOSIntent) لتجهيز فواتير ثابتة القيمة — معاينة للزبين فقط دون دفع',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'إصدار صلاحية لمحطة', icon: Icons.badge_outlined, subtitle: 'مراجعة موقعة ← إنشاء بمفتاح عملية — الاعتماد يُعرض مرة واحدة'),
            const SizedBox(height: 8),
            TextField(controller: grantTerminalCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف المحطة', prefixIcon: Icon(Icons.point_of_sale_outlined))),
            const SizedBox(height: 10),
            if (grantReviewToken != null) CopyableBlock(label: 'reviewToken (مراجعة الصلاحية)', text: grantReviewToken!),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'مراجعة الصلاحية', icon: Icons.fact_check_outlined, onPressed: busy ? null : grantReviewStep)),
              const SizedBox(width: 8),
              Expanded(child: ServerPrimaryButton(label: 'إصدار الصلاحية', icon: Icons.badge_outlined, onPressed: busy || grantReviewToken == null ? null : grantCreateStep)),
            ]),
            if (grantReceipt != null) ServerInfoRow(label: 'الصلاحية', value: '${shortRef(serverText(grantReceipt!, 'id'))} · ${serverText(grantReceipt!, 'status')}', icon: Icons.badge_outlined),
            if (intentCredential != null) CopyableBlock(label: 'اعتماد المحطة للفواتير (يُعرض مرة واحدة!)', text: intentCredential!),
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'استطلاعات وإبطال', icon: Icons.search_rounded, subtitle: 'حالة صلاحية بمعرفها أو طلب فاتورة بمعرفه — والإبطال بقرار المالك'),
            const SizedBox(height: 8),
            TextField(controller: grantIdCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف الصلاحية (Grant ID)', prefixIcon: Icon(Icons.badge_outlined))),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'حالة الصلاحية', icon: Icons.search_outlined, onPressed: busy ? null : grantStatusOf)),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                onPressed: busy ? null : revokeGrant,
                icon: const Icon(Icons.block_outlined, size: 16),
                label: const Text('إبطال الصلاحية', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              )),
            ]),
            if (grantStatusRes != null) ServerInfoRow(label: 'الصلاحية', value: '${serverText(grantStatusRes!, 'status')} · ${serverText(grantStatusRes!, 'effectiveStatus')} · تنتهي ${serverText(grantStatusRes!, 'expiresAt')}', icon: Icons.badge_outlined),
            const Divider(height: 18),
            TextField(controller: intentIdCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف طلب الفاتورة (Intent ID)', prefixIcon: Icon(Icons.receipt_outlined))),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'حالة الطلب', icon: Icons.search_outlined, onPressed: busy ? null : intentStatusOf)),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                onPressed: busy ? null : revokeIntent,
                icon: const Icon(Icons.block_outlined, size: 16),
                label: const Text('إبطال الطلب', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              )),
            ]),
            if (intentStatusRes != null) ServerInfoRow(label: 'الطلب', value: '${serverText(intentStatusRes!, 'status')} · ${serverText(intentStatusRes!, 'paymentStatus')}', icon: Icons.receipt_outlined),
            const Divider(height: 18),
            TextField(controller: previewCodeCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'رمز معاينة الزبون (reviewCode)', prefixIcon: Icon(Icons.preview_outlined))),
            const SizedBox(height: 6),
            ServerSecondaryButton(label: 'معاينة فاتورة الزبون', icon: Icons.visibility_outlined, onPressed: busy ? null : customerPreviewOf),
            if (previewRes != null) ...[
              ServerInfoRow(label: 'النشاط', value: serverText(previewRes!, 'merchantName')),
              ServerInfoRow(label: 'الفرع', value: serverText(previewRes!, 'branchName')),
              ServerInfoRow(label: 'الفاتورة', value: serverText(previewRes!, 'externalInvoiceId')),
              ServerInfoRow(label: 'المبلغ', value: '${serverMoney(previewRes!['amount'])} ${serverMoney(previewRes!['currency'])}'),
              ServerInfoRow(label: 'حالة الدفع', value: serverText(previewRes!, 'paymentStatus')),
            ],
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
          child: Column(children: [
            ServerSectionHeader(title: 'طرف المحطة (باعتماد ExternalPOSIntent)', icon: Icons.terminal_rounded, subtitle: 'الصق اعتماد المحطة لتجهيز فواتير أو استعلام حالتها أو إبطالها'),
            const SizedBox(height: 8),
            TextField(controller: credentialCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'اعتماد المحطة (grantId.raw)', prefixIcon: Icon(Icons.key_outlined))),
            const SizedBox(height: 8),
            TextField(controller: termIntentCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف طلب الفاتورة (Intent ID)', prefixIcon: Icon(Icons.receipt_outlined))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'حالة الطلب من المحطة', icon: Icons.search_outlined, onPressed: busy ? null : terminalStatusOf)),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                onPressed: busy ? null : terminalRevoke,
                icon: const Icon(Icons.block_outlined, size: 16),
                label: const Text('إبطال من المحطة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              )),
            ]),
            const Divider(height: 18),
            TextField(controller: invRefCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'مرجع الفاتورة (لاتيني صغير ثابت)', prefixIcon: Icon(Icons.tag_outlined))),
            const SizedBox(height: 8),
            TextField(controller: amountCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'المبلغ (ثمانية منازل مثل 12.50000000)', prefixIcon: Icon(Icons.payments_outlined))),
            const SizedBox(height: 8),
            TextField(controller: currencyCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'العملة (تطابق عملة الفرع)', prefixIcon: Icon(Icons.currency_exchange_outlined))),
            const SizedBox(height: 10),
            ServerPrimaryButton(label: 'تجهيز فاتورة من المحطة', icon: Icons.post_add_outlined, onPressed: busy ? null : terminalPrepare),
            if (terminalRes != null) ...[
              if (terminalRes!['reviewCode'] != null) CopyableBlock(label: 'reviewCode (أظهره للزبون)', text: serverText(terminalRes!, 'reviewCode')),
              if (terminalRes!['receipt'] != null)
                ServerInfoRow(label: 'الطلب', value: '${serverText(serverMap(terminalRes!['receipt']) ?? const {}, 'externalInvoiceId')} · ${serverText(serverMap(terminalRes!['receipt']) ?? const {}, 'status')}', icon: Icons.receipt_outlined),
            ],
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
      ],
    );
  }
}

/// ---------- تبويب المدفوعات الداخلية ----------
class _PaymentsTab extends StatefulWidget {
  const _PaymentsTab();
  @override
  State<_PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<_PaymentsTab> {
  final api = PosMarketApi.instance;
  final reviewCodeCtrl = TextEditingController();
  final pocketCtrl = TextEditingController();
  String? payReviewToken;
  Map<String, dynamic>? payRes;
  // استطلاعات
  final paymentIdCtrl = TextEditingController();
  final opKeyCtrl = TextEditingController();
  final credentialCtrl = TextEditingController();
  final termIntentCtrl = TextEditingController();
  Map<String, dynamic>? statusRes;
  // مرتجع
  String? refundReviewToken;
  Map<String, dynamic>? refundRes;
  Map<String, dynamic>? payReview;

  bool busy = false;
  String? error;

  @override
  void dispose() {
    reviewCodeCtrl.dispose();
    pocketCtrl.dispose();
    paymentIdCtrl.dispose();
    opKeyCtrl.dispose();
    credentialCtrl.dispose();
    termIntentCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reviewPayment() => run(() async {
        final res = await api.paymentReview(reviewCode: reviewCodeCtrl.text.trim(), customerPocketId: pocketCtrl.text.trim());
        setState(() {
          payReview = res;
          payReviewToken = serverText(res, 'reviewToken');
        });
      });

  Future<void> confirmPayment() => run(() async {
        if (payReviewToken == null) throw Exception('ابدأ بمراجعة الدفع أولاً');
        final key = newOperationKey();
        final res = await api.paymentConfirm(
            reviewCode: reviewCodeCtrl.text.trim(),
            customerPocketId: pocketCtrl.text.trim(),
            reviewToken: payReviewToken!,
            idempotencyKey: key);
        setState(() {
          payRes = res;
          payReviewToken = null;
          payReview = null;
        });
      });

  Future<void> customerStatusOf() => run(() async {
        final res = await api.paymentCustomerStatus(paymentIdCtrl.text.trim());
        setState(() => statusRes = serverMap(res['receipt']));
      });

  Future<void> ownerStatusOf() => run(() async {
        final res = await api.paymentOwnerStatus(paymentIdCtrl.text.trim());
        setState(() => statusRes = serverMap(res['receipt']));
      });

  Future<void> opStatusOf() => run(() async {
        final res = await api.paymentCustomerOperationStatus(opKeyCtrl.text.trim());
        if (mounted) setState(() => statusRes = serverMap(res['receipt']));
      });

  Future<void> terminalStatusOf() => run(() async {
        final res = await api.paymentTerminalStatus(termIntentCtrl.text.trim(), credentialCtrl.text.trim());
        final receipt = res['receipt'];
        if (mounted) setState(() => statusRes = receipt is Map ? Map<String, dynamic>.from(receipt) : Map<String, dynamic>.from(res));
      });

  Future<void> reviewRefund() => run(() async {
        final res = await api.refundReview(paymentIdCtrl.text.trim());
        setState(() => refundReviewToken = serverText(res, 'reviewToken'));
      });

  Future<void> confirmRefund() => run(() async {
        if (refundReviewToken == null) throw Exception('ابدأ بمراجعة المرتجع أولاً');
        final key = newOperationKey();
        final res = await api.refundConfirm(paymentId: paymentIdCtrl.text.trim(), reviewToken: refundReviewToken!, idempotencyKey: key);
        setState(() {
          refundRes = res;
          refundReviewToken = null;
        });
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'الدفع الداخلي التجريبي (Sandbox)',
          icon: Icons.payments_outlined,
          subtitle: 'دفع داخلي بقيود مزدوجة فقط داخل بيئة الاختبار المعزولة — لا مزود خارجي ولا تسوية إنتاجية',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'دفع فاتورة خارجية (الزبون)', icon: Icons.shopping_cart_checkout_rounded, subtitle: 'رمز المعاينة من المحطة + جيبك النقدي بعملة الفاتورة'),
            const SizedBox(height: 8),
            TextField(controller: reviewCodeCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'رمز المعاينة (reviewCode)', prefixIcon: Icon(Icons.preview_outlined))),
            const SizedBox(height: 8),
            TextField(controller: pocketCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف جيبك النقدي (Customer Pocket ID)', prefixIcon: Icon(Icons.account_balance_wallet_outlined))),
            const SizedBox(height: 10),
            if (payReviewToken != null) CopyableBlock(label: 'reviewToken (معاينة الدفع)', text: payReviewToken!),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'مراجعة الدفع', icon: Icons.fact_check_outlined, onPressed: busy ? null : reviewPayment)),
              const SizedBox(width: 8),
              Expanded(child: ServerPrimaryButton(label: 'تأكيد الدفع', icon: Icons.payment_rounded, onPressed: busy || payReviewToken == null ? null : confirmPayment)),
            ]),
            if (payReview != null) ...[
              ServerInfoRow(label: 'النشاط', value: serverText(payReview!, 'merchantName')),
              ServerInfoRow(label: 'الفرع', value: serverText(payReview!, 'branchName')),
              ServerInfoRow(label: 'الفاتورة', value: serverText(payReview!, 'externalInvoiceId')),
              ServerInfoRow(label: 'المبلغ', value: '${serverMoney(payReview!['amount'])} ${serverMoney(payReview!['currency'])}'),
              ServerInfoRow(label: 'المتاح بجيبك', value: serverMoney(payReview!['availableFrom'])),
              ServerInfoRow(label: 'حد المخاطر (USD)', value: serverMoney(payReview!['riskAmountUsd'])),
            ],
            if (payRes != null && payRes!['receipt'] != null)
              _PaymentReceiptLine(receipt: serverMap(payRes!['receipt']) ?? const {}),
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          child: Column(children: [
            ServerSectionHeader(title: 'استطلاع حالة دفع', icon: Icons.search_rounded, subtitle: 'بمعرف الدفع للزبين/المالك، أو بمفتاح العملية، أو من طرف المحطة'),
            const SizedBox(height: 8),
            TextField(controller: paymentIdCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف الدفع (Payment ID)', prefixIcon: Icon(Icons.receipt_outlined))),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'حالة (زبون)', icon: Icons.person_search_outlined, onPressed: busy ? null : customerStatusOf)),
              const SizedBox(width: 8),
              Expanded(child: ServerSecondaryButton(label: 'حالة (مالك)', icon: Icons.storefront_outlined, onPressed: busy ? null : ownerStatusOf)),
            ]),
            const SizedBox(height: 8),
            TextField(controller: opKeyCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'مفتاح العملية (للزبين)', prefixIcon: Icon(Icons.vpn_key_outlined))),
            const SizedBox(height: 6),
            ServerSecondaryButton(label: 'إيصال بمفتاح العملية', icon: Icons.receipt_outlined, onPressed: busy ? null : opStatusOf),
            const SizedBox(height: 8),
            TextField(controller: credentialCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'اعتماد المحطة (ExternalPOSIntent)', prefixIcon: Icon(Icons.key_outlined))),
            const SizedBox(height: 6),
            TextField(controller: termIntentCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف طلب الفاتورة (Intent ID)', prefixIcon: Icon(Icons.receipt_outlined))),
            const SizedBox(height: 6),
            ServerSecondaryButton(label: 'حالة الدفع من المحطة', icon: Icons.terminal_rounded, onPressed: busy ? null : terminalStatusOf),
            if (statusRes != null) _PaymentReceiptLine(receipt: statusRes!),
          ]),
        ),
        const SizedBox(height: 10),
        ServerCard(
          borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
          child: Column(children: [
            ServerSectionHeader(title: 'مرتجع كامل (المالك)', icon: Icons.undo_rounded, subtitle: 'قيد عكسي كامل لدفع داخلي — مراجعة ثم تأكيد بمفتاح عملية'),
            const SizedBox(height: 8),
            if (refundReviewToken != null) CopyableBlock(label: 'reviewToken (معاينة المرتجع)', text: refundReviewToken!),
            Row(children: [
              Expanded(child: ServerSecondaryButton(label: 'مراجعة المرتجع', icon: Icons.fact_check_outlined, onPressed: busy ? null : reviewRefund)),
              const SizedBox(width: 8),
              Expanded(child: ServerPrimaryButton(label: 'تأكيد المرتجع', icon: Icons.undo_outlined, onPressed: busy || refundReviewToken == null ? null : confirmRefund)),
            ]),
            if (refundRes != null && refundRes!['receipt'] != null)
              _PaymentReceiptLine(receipt: serverMap(refundRes!['receipt']) ?? const {}),
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
      ],
    );
  }
}

/// سطر إيصال دفع داخلي
class _PaymentReceiptLine extends StatelessWidget {
  final Map<String, dynamic> receipt;
  const _PaymentReceiptLine({required this.receipt});

  @override
  Widget build(BuildContext context) {
    if (receipt.isEmpty) return const SizedBox.shrink();
    final refund = serverMap(receipt['refund']);
    return Column(children: [
      ServerInfoRow(label: 'الدفع', value: shortRef(serverText(receipt, 'paymentId')), icon: Icons.tag),
      ServerInfoRow(label: 'النشاط/الفرع', value: '${serverText(receipt, 'merchantName')} · ${serverText(receipt, 'branchName')}'),
      ServerInfoRow(label: 'الفاتورة', value: serverText(receipt, 'externalInvoiceId')),
      ServerInfoRow(label: 'المبلغ', value: '${serverMoney(receipt['amount'])} ${serverMoney(receipt['currency'])}'),
      ServerInfoRow(label: 'الحالة', value: serverText(receipt, 'status'), valueColor: serverText(receipt, 'status').contains('REFUND') ? A2Z.warnOf(context) : A2Z.okOf(context)),
      ServerInfoRow(label: 'رقم القيد', value: serverText(receipt, 'entryNumber'), icon: Icons.menu_book),
      if (refund != null) ServerInfoRow(label: 'قيد المرتجع', value: serverText(refund, 'entryNumber'), icon: Icons.undo_outlined),
    ]);
  }
}
