// ============================================================
// A2Z HORIZON — مطالبات مرتجع النقد المودع (POS Deposited Cash)
// GET /admin/deposited-cash-return-claims — تقرير الإدارة القراءة فقط
// لمطالبات الكاشير على نقد بيع مودَع بالكامل بالبنك/الخزينة.
// التقرير صريح: لا حركة مالية، لا توثيق خارجي للنقد، لا تعليمات صرف نقدي.
// الترقيم عبر cursor (50 مطالبة بالصفحة).
// ============================================================

import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';

class AdminDepositedCashView extends StatefulWidget {
  const AdminDepositedCashView({super.key});

  @override
  State<AdminDepositedCashView> createState() => _AdminDepositedCashViewState();
}

class _AdminDepositedCashViewState extends State<AdminDepositedCashView> {
  final api = AdminFinApi.instance;
  List<Map<String, dynamic>> claims = [];
  String? nextCursor;
  String? error;
  String? notice;
  bool busy = false;
  bool loadingMore = false;
  String _filter = 'ALL';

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
      final res = await api.depositedCashReturnClaims();
      if (!mounted) return;
      setState(() {
        claims = serverRows(res['claims']);
        nextCursor = res['nextCursor']?.toString();
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadMore() async {
    if (loadingMore || nextCursor == null || nextCursor!.isEmpty) return;
    setState(() {
      loadingMore = true;
      error = null;
    });
    try {
      final res = await api.depositedCashReturnClaims(cursor: nextCursor);
      if (!mounted) return;
      final more = serverRows(res['claims']);
      setState(() {
        claims = [...claims, ...more];
        nextCursor = res['nextCursor']?.toString();
        if (more.isEmpty) notice = 'انتهت القائمة — لا صفحات إضافية';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'ALL') return claims;
    return claims.where((c) => serverText(c, 'status') == _filter).toList();
  }

  static const _statusInfo = {
    'REQUESTED': {'text': 'طلب كاشير بانتظار اعتماد المالك', 'tone': 'warn'},
    'HELD': {'text': 'محتجز — مبلغ محجوز بالفرع', 'tone': 'info'},
    'RECONCILIATION_REQUIRED': {'text': 'يحتاج تسوية', 'tone': 'bad'},
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'مطالبات مرتجع النقد المودع',
        subtitle: 'تقرير إداري قراءة فقط — ${claims.length} مطالبة معروضة',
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
          if (busy && claims.isEmpty) const LoadingView(label: 'جارٍ جلب المطالبات من الخادم…'),
          if (error != null) ServerNotice(message: error!),
          if (notice != null) ServerNotice(message: notice!, error: false),

          // لافتة الحدود الصريحة للتقرير
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: A2Z.warnOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'هذا تقرير مراقبة فقط: لا حركة مالية، لا توثيق خارجي للنقد، ولا تعليمات صرف نقدي. '
                    'اعتماد/رفض/إلغاء المطالبات من تطبيق الكاشير والمالك — وفق دورة المستندات الفعلية.',
                    style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w700, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // فلاتر الحالة
          DropdownButtonFormField<String>(
            key: ValueKey('dc-filter-$_filter'),
            initialValue: _filter,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            decoration: InputDecoration(
              labelText: 'فلتر حالة المطالبة',
              prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            items: [
              DropdownMenuItem(value: 'ALL', child: Text('الكل (${claims.length})')),
              for (final e in _statusInfo.entries)
                DropdownMenuItem(
                    value: e.key,
                    child: Text(
                        '${e.value['text']} (${claims.where((c) => serverText(c, 'status') == e.key).length})')),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _filter = v);
            },
          ),
          const SizedBox(height: 14),

          if (_filtered.isEmpty && !busy)
            const ServerEmpty(
              title: 'لا توجد مطالبات مرتجع نقد مودع',
              sub: 'تظهر المطالبات هنا فور إنشاء كاشير طلب مرتجعاً على نقد مودَع بالكامل',
              icon: Icons.point_of_sale_rounded,
            ),

          for (final c in _filtered) _buildClaimCard(context, c),

          if (nextCursor != null && nextCursor!.isNotEmpty) ...[
            const SizedBox(height: 8),
            ServerSecondaryButton(
              label: loadingMore ? 'جارٍ جلب المزيد…' : 'تحميل المزيد (الصفحة التالية)',
              icon: Icons.expand_more_rounded,
              onPressed: loadingMore ? null : loadMore,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildClaimCard(BuildContext context, Map<String, dynamic> c) {
    final status = serverText(c, 'status');
    final info = _statusInfo[status] ?? {'text': status, 'tone': 'mute'};
    final lines = serverRows(c['selectedLines']);
    final held = serverBool(c['held']);
    final expired = serverBool(c['expiredAwaitingNoHandbackConfirmation']);

    return ServerCard(
      borderColor: (expired ? A2Z.destructiveOf(context) : (held ? A2Z.infoOf(context) : A2Z.warnOf(context)))
          .withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'مطالبة #${serverInt(c['sequence']) ?? 0} — فاتورة ${_shortId(serverText(c, 'invoiceId'))}',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              StatusChip(expired ? 'منتهية بلا إقرار' : info['text']!, tone: expired ? 'bad' : info['tone']!, small: true),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'المبلغ المطلوب',
              value: '${serverMoney(c['amount'])} ${serverText(c, 'currency')}',
              icon: Icons.request_quote_rounded,
              valueColor: A2Z.warnOf(context)),
          ServerInfoRow(
              label: 'مراجعة المطالبة (revision)', value: '${serverInt(c['revision']) ?? 0}', icon: Icons.history_rounded),
          ServerInfoRow(
              label: 'سطور المرتجع المختارة',
              value: '${lines.length} سطراً${lines.isNotEmpty ? ' (${_linesTotal(lines)})' : ''}',
              icon: Icons.list_alt_rounded),
          ServerInfoRow(
              label: 'الكاشير / المالك', value: '${_shortId(serverText(c, 'cashierUserId'))} / ${_shortId(serverText(c, 'ownerUserId'))}', icon: Icons.people_alt_rounded),
          ServerInfoRow(
              label: 'الفرع / الجيب',
              value: '${_shortId(serverText(c, 'branchWalletId'))} / ${_shortId(serverText(c, 'branchPocketId'))}',
              icon: Icons.storefront_rounded),
          ServerInfoRow(
              label: 'تنتهي',
              value: _short(serverText(c, 'expiresAt')),
              icon: Icons.timer_outlined,
              valueColor: expired ? A2Z.destructiveOf(context) : null),
          if (serverText(c, 'reportedAt').isNotEmpty)
            ServerInfoRow(
                label: 'إقرار التسليم المادي', value: serverText(c, 'reportedAt'), icon: Icons.handshake_rounded),
          if (serverText(c, 'physicalDocumentRef').isNotEmpty)
            ServerInfoRow(
                label: 'مرجع إقرار النقد', value: serverText(c, 'physicalDocumentRef'), icon: Icons.description_outlined),
          if (serverText(c, 'stockRestoredAt').isNotEmpty)
            ServerInfoRow(
                label: 'إعادة المخزون', value: serverText(c, 'stockRestoredAt'), icon: Icons.inventory_2_rounded),
          if (serverText(c, 'goodsReceiptRef').isNotEmpty)
            ServerInfoRow(
                label: 'مرجع استلام البضاعة', value: serverText(c, 'goodsReceiptRef'), icon: Icons.inbox_rounded),
          if (serverText(c, 'reviewNote').isNotEmpty)
            ServerInfoRow(label: 'ملاحظة المراجعة', value: serverText(c, 'reviewNote'), icon: Icons.notes_rounded),

          if (lines.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: A2Z.lineOf(context)),
              child: ExpansionTile(
                dense: true,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 4),
                title: Text('تفصيل السطور المختارة',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
                children: [
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                                'سطر #${serverInt(l['index']) ?? 0} — كمية ${serverInt(l['quantity']) ?? 0} • وحدات مخزون ${serverInt(l['stockUnits']) ?? 0}',
                                style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                          ),
                          Text(serverMoney(l['lineTotal']),
                              style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: A2Z.inkOf(context))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _linesTotal(List<Map<String, dynamic>> lines) {
    double total = 0;
    for (final l in lines) {
      total += double.tryParse(serverMoney(l['lineTotal'])) ?? 0;
    }
    return total.toStringAsFixed(total == total.roundToDouble() ? 0 : 2);
  }

  static String _shortId(String id) => id.length > 8 ? id.substring(0, 8) : (id.isEmpty ? '—' : id);

  static String _short(String iso) =>
      iso.length > 16 ? iso.substring(0, 16).replaceFirst('T', ' ') : (iso.isEmpty ? '—' : iso);
}
