// ============================================================
// A2Z HORIZON — النزاعات (العميل — مسارات disputes الخادمية)
// فتح نزاع على طلب/قيد محاسبي/إيصال نقطة بيع، متابعة الأحداث
// والقرار، وإضافة ملاحظات العميل — لا حركة مالية عبر النزاع.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

String _caseStatusAr(String s) => {
      'OPEN': 'مفتوح',
      'IN_REVIEW': 'قيد المراجعة',
      'CLOSED': 'غلق',
    }[s] ??
    s;

String _decisionAr(String s) => {
      'UPHELD': 'مؤيد للعميل',
      'NOT_UPHELD': 'غير مؤيد',
      'SEPARATE_FINANCIAL_REVIEW': 'مراجعة مالية منفصلة',
      'null': '—',
    }[s] ??
    (s.isEmpty ? '—' : s);

String _eventAr(String s) => {
      'OPENED': 'فتح النزاع',
      'CUSTOMER_NOTE': 'ملاحظة العميل',
      'MERCHANT_RESPONSE': 'رد التاجر',
      'REVIEW_STARTED': 'بدء المراجعة',
      'DECISION': 'القرار',
    }[s] ??
    s;

class DisputesServerView extends StatefulWidget {
  const DisputesServerView({super.key});

  @override
  State<DisputesServerView> createState() => _DisputesServerViewState();
}

class _DisputesServerViewState extends State<DisputesServerView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> cases = [];
  String? nextCursor;

  // تفاصيل مفتوحة
  String? openCaseId;
  Map<String, dynamic>? detail;

  // نص ملاحظة النزاع — حقل واحد في الـState كي لا يضيع النص عند إعادة
  // البناء ولا يُدمَّر متحكم وهو ما زال مربوطاً بحقل الإدخال.
  final TextEditingController noteCtrl = TextEditingController();

  // مراقبة نتيجة عملية غير مؤكدة
  Timer? _watchTimer;
  String? _watchKey;
  Map<String, dynamic>? _watchStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AppState>().hasServerSession) load();
      if (mounted && !context.read<AppState>().hasServerSession) setState(() => loading = false);
    });
  }

  @override
  void dispose() {
    _watchTimer?.cancel();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() body) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await body();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load({bool more = false}) => run(() async {
        final res = await CustomerFinApi.disputesList(
            scope: 'customer', limit: 20, after: more ? nextCursor : null);
        if (!mounted) return;
        setState(() {
          final rows = serverRows(res['items']);
          cases = more ? [...cases, ...rows] : rows;
          nextCursor = res['nextCursor']?.toString();
          loading = false;
        });
      });

  void _watchOp(String key) {
    setState(() {
      _watchKey = key;
      _watchStatus = null;
    });
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollWatch());
    _pollWatch();
  }

  Future<void> _pollWatch() async {
    if (_watchKey == null || _watchKey!.isEmpty || !mounted) return;
    try {
      final st = await CustomerFinApi.disputeOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> openDetail(String caseId) => run(() async {
        final res = await CustomerFinApi.disputesDetail(caseId, scope: 'customer', limit: 20, afterRevision: 0);
        if (!mounted) return;
        setState(() {
          if (openCaseId != caseId) noteCtrl.clear();
          openCaseId = caseId;
          detail = res;
        });
      });

  Future<void> addNote(String caseId, int revision, String note) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.disputeCustomerNote(
            caseId: caseId,
            expectedRevision: revision,
            note: note,
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await openDetail(caseId);
        await load();
      });

  Future<void> openDispute({
    required String subjectKind,
    required String reference,
    required String reasonCode,
    required String note,
  }) =>
      run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.disputeOpen(
            subjectKind: subjectKind,
            reference: reference,
            reasonCode: reasonCode,
            note: note,
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'النزاعات',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'خدمة النزاعات تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'النزاعات',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.gavel_outlined), text: 'نزاعاتي'),
                Tab(icon: Icon(Icons.report_outlined), text: 'فتح نزاع'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => load(),
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(children: [_listTab(context), _openTab(context)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listTab(BuildContext context) {
    final open = openCaseId != null && detail != null;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'نزاعاتي',
            icon: Icons.gavel_outlined,
            subtitle: 'حالات المراجعة وأحداثها — لا استرداد ولا حركة مالية عبر النزاع'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (open) _detailCard(context),
        if (cases.isEmpty && !loading) const ServerEmpty(title: 'لا توجد نزاعات', icon: Icons.gavel_outlined),
        for (final c in cases) _caseCard(context, c),
        if (nextCursor != null && nextCursor!.isNotEmpty)
          ServerSecondaryButton(
              label: 'تحميل المزيد', icon: Icons.expand_more_rounded, onPressed: busy ? null : () => load(more: true)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _caseCard(BuildContext context, Map<String, dynamic> c) {
    final status = serverText(c, 'status');
    final id = serverText(c, 'id');
    final expanded = openCaseId == id;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${kDisputeSubjects[serverText(c, 'subjectKind')] ?? serverText(c, 'subjectKind')} · ${serverText(c, 'referenceCode')}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status == 'CLOSED' ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Text(_caseStatusAr(status),
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'السبب',
              value: kDisputeReasons[serverText(c, 'reasonCode')] ?? serverText(c, 'reasonCode'),
              icon: Icons.help_outline_outlined),
          if (serverText(c, 'decisionCode').isNotEmpty)
            ServerInfoRow(
                label: 'القرار', value: _decisionAr(serverText(c, 'decisionCode')), valueColor: A2Z.primaryOf(context)),
          ServerInfoRow(label: 'المراجعة', value: serverText(c, 'revision'), icon: Icons.history_outlined),
          ServerInfoRow(label: 'فُتح', value: serverDate(serverText(c, 'createdAt')), icon: Icons.schedule_outlined),
          ServerInfoRow(label: 'آخر تحديث', value: serverDate(serverText(c, 'updatedAt')), icon: Icons.update_outlined),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: busy ? null : () => expanded ? setState(() {
              noteCtrl.clear();
              openCaseId = null;
              detail = null;
            }) : openDetail(id),
            icon: Icon(expanded ? Icons.unfold_less_rounded : Icons.unfold_more_rounded, size: 16),
            label: Text(expanded ? 'إخفاء التفاصيل' : 'التفاصيل والأحداث',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailCard(BuildContext context) {
    final current = detail!['current'] is Map ? Map<String, dynamic>.from(detail!['current']) : null;
    final events = serverRows(detail!['events']);
    final revision = (current?['revision'] as num?)?.toInt() ?? 0;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.article_outlined, size: 18, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('تفاصيل النزاع ${serverText(current ?? {}, 'referenceCode')}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              IconButton(
                tooltip: 'إغلاق التفاصيل',
                onPressed: () => setState(() {
                  noteCtrl.clear();
                  openCaseId = null;
                  detail = null;
                }),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          ServerInfoRow(label: 'الحالة', value: _caseStatusAr(serverText(current ?? {}, 'status'))),
          ServerInfoRow(label: 'المراجعة', value: serverText(current ?? {}, 'revision')),
          const SizedBox(height: 8),
          const ServerSectionHeader(title: 'سجل الأحداث', icon: Icons.timeline_outlined),
          const SizedBox(height: 6),
          if (events.isEmpty)
            Text('لا توجد أحداث بعد', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
          for (final e in events)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(A2ZRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(_eventAr(serverText(e, 'kind')),
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.inkOf(context))),
                      ),
                      Text(serverText(e, 'actorRole'),
                          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                    ],
                  ),
                  if (serverText(e, 'note').isNotEmpty)
                    Text(serverText(e, 'note'),
                        style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.4)),
                  ServerInfoRow(label: 'التوقيت', value: serverDate(serverText(e, 'createdAt'))),
                ],
              ),
            ),
          if (['OPEN', 'IN_REVIEW'].contains(serverText(current ?? {}, 'status')) && revision > 0) ...[
            const SizedBox(height: 8),
            const ServerSectionHeader(title: 'إضافة ملاحظة', icon: Icons.edit_note_outlined),
            const SizedBox(height: 6),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'ملاحظتك (نص عادي فقط — بلا روابط أو أرقام هواتف)',
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
            ),
            const SizedBox(height: 8),
            ServerPrimaryButton(
              label: 'إرسال الملاحظة',
              icon: Icons.send_outlined,
              onPressed: busy ? null : () async {
                final note = noteCtrl.text.trim();
                if (note.isEmpty) {
                  if (mounted) setState(() => error = 'اكتب نص الملاحظة أولاً');
                  return;
                }
                await addNote(serverText(current ?? {}, 'id'), revision, note);
                // يُمسح الحقل عند النجاح فقط — عند الفشل يبقى النص لتعديله وإعادة الإرسال.
                if (mounted && error == null) noteCtrl.clear();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _openTab(BuildContext context) {
    return _DisputeOpenPanel(onOpened: (key) {
      _watchOp(key);
      load();
      DefaultTabController.maybeOf(context)?.animateTo(0);
    });
  }

  Widget _opBanner(BuildContext context) {
    final st = _watchStatus;
    final found = st?['found'] == true;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_outlined, size: 18, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('مراقبة نتيجة العملية',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              IconButton(tooltip: 'تحديث', onPressed: _pollWatch, icon: const Icon(Icons.refresh_rounded)),
              IconButton(
                tooltip: 'إخفاء',
                onPressed: () {
                  _watchTimer?.cancel();
                  setState(() => _watchKey = null);
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          ServerInfoRow(label: 'مفتاح العملية', value: _watchKey ?? '—', icon: Icons.vpn_key_outlined),
          ServerInfoRow(
              label: 'الحالة',
              value: found ? 'وُجد الإيصال التاريخي' : 'قيد التحقق التلقائي…',
              valueColor: found ? A2Z.okOf(context) : A2Z.warnOf(context)),
        ],
      ),
    );
  }
}

/// لوحة فتح نزاع جديد.
class _DisputeOpenPanel extends StatefulWidget {
  const _DisputeOpenPanel({required this.onOpened});

  final void Function(String key) onOpened;

  @override
  State<_DisputeOpenPanel> createState() => _DisputeOpenPanelState();
}

class _DisputeOpenPanelState extends State<_DisputeOpenPanel> {
  final referenceCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String subjectKind = 'ORDER';
  String reasonCode = 'OTHER';
  String? flowError;
  bool busyFlag = false;

  @override
  void dispose() {
    referenceCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    final key = ApiClient.generateIdempotencyKey();
    try {
      if (referenceCtrl.text.trim().isEmpty) throw 'أدخل مرجع العملية (رقم الطلب أو القيد)';
      if (noteCtrl.text.trim().isEmpty) throw 'اكتب وصف المشكلة';
      await CustomerFinApi.disputeOpen(
        subjectKind: subjectKind,
        reference: referenceCtrl.text.trim(),
        reasonCode: reasonCode,
        note: noteCtrl.text.trim(),
        idempotencyKey: key,
      );
      if (!mounted) return;
      widget.onOpened(key);
    } on ApiException catch (e) {
      if (mounted && e.statusCode == null) widget.onOpened(key);
      if (mounted) setState(() => flowError = e.toString());
    } catch (e) {
      if (mounted) setState(() => flowError = e.toString());
    } finally {
      if (mounted) setState(() => busyFlag = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'فتح نزاع',
            icon: Icons.report_outlined,
            subtitle: 'اختر نوع العملية ومرجعها وسبب النزاع — نص عادي فقط بلا روابط أو أرقام'),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: subjectKind,
                items: [
                  for (final e in kDisputeSubjects.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                decoration: InputDecoration(
                  labelText: 'نوع العملية',
                  prefixIcon: const Icon(Icons.category_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
                onChanged: (v) => setState(() => subjectKind = v ?? 'ORDER'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: referenceCtrl,
                decoration: InputDecoration(
                  labelText: 'مرجع العملية (رقم الطلب أو القيد أو الإيصال)',
                  prefixIcon: const Icon(Icons.tag_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: reasonCode,
                items: [
                  for (final e in kDisputeReasons.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                decoration: InputDecoration(
                  labelText: 'سبب النزاع',
                  prefixIcon: const Icon(Icons.help_outline_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
                onChanged: (v) => setState(() => reasonCode = v ?? 'OTHER'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'وصف المشكلة (حتى 600 حرفاً)',
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
              ),
              const SizedBox(height: 8),
              if (flowError != null) ServerNotice(message: flowError!),
              const SizedBox(height: 4),
              ServerPrimaryButton(
                label: 'فتح النزاع',
                icon: Icons.gavel_outlined,
                onPressed: busyFlag ? null : submit,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
