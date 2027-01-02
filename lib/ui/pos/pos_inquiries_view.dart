// ============================================================
// A2Z HORIZON — استفسارات العملاء المتصلة لنقطة البيع
// قائمة استفسارات زبائن فروع الكاشير (OPEN/ANSWERED/CLOSED) مع
// رد مباشر وإغلاق الاستفسار — كلها عبر مسارات الخادم.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import '../common/server_ui_kit.dart';

/// قص جزء التاريخ من ISO timestamp للعرض (2025-01-02T… → 02-01 …)
String _trimIso(String iso) {
  if (iso.length < 19) return iso;
  final date = iso.substring(0, 10);
  final time = iso.substring(11, 16);
  final parts = date.split('-');
  return parts.length == 3 ? '${parts[2]}-${parts[1]} $time' : '$date $time';
}

/// شاشة استفسارات العملاء من الخادم (رد + إغلاق)
class PosInquiriesView extends StatefulWidget {
  const PosInquiriesView({super.key});
  @override
  State<PosInquiriesView> createState() => _PosInquiriesViewState();
}

class _PosInquiriesViewState extends State<PosInquiriesView> {
  final api = PosMarketApi.instance;
  List<Map<String, dynamic>> inquiries = [];
  String filter = 'ALL';
  bool loading = false;
  String? error;
  int? account;
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;

  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> run(Future<void> Function() fn) async {
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> load() => run(() async {
        final res = await api.posInquiries();
        if (!sameAccount) return;
        setState(() => inquiries = serverRows(res['inquiries']));
      });

  Future<void> reply(Map<String, dynamic> inquiry, String text) => run(() async {
        if (text.trim().isEmpty || text.trim().length > 500) throw Exception('نص الرد بين 1 و 500 حرف');
        await api.posInquiryReply(serverText(inquiry, 'id'), text.trim());
        await load();
      });

  Future<void> closeInquiry(Map<String, dynamic> inquiry) => run(() async {
        await api.posInquiryClose(serverText(inquiry, 'id'));
        await load();
      });

  void showReplySheet(Map<String, dynamic> inquiry) {
    final controller = TextEditingController();
    bool busy = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                  child: Text('الرد على استفسار ${shortRef(serverText(inquiry, 'id'))}',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx)))),
              IconButton(onPressed: busy ? null : () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
            ]),
            Text('من ${inquiry['customerName'] ?? 'زبون'} · ${inquiry['customerPhone'] ?? ''}',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx))),
            const SizedBox(height: 8),
            ServerCard(margin: EdgeInsets.zero, child: Text(inquiry['message'] ?? '', style: const TextStyle(fontSize: 12.5, height: 1.5))),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              enabled: !busy,
              maxLines: 4,
              minLines: 2,
              decoration: const InputDecoration(
                labelText: 'نص الرد (حتى 500 حرف)',
                alignLabelWithHint: true,
                prefixIcon: Icon(Icons.reply_outlined),
              ),
            ),
            const SizedBox(height: 12),
            ServerPrimaryButton(
              label: 'إرسال الرد للزبون',
              icon: Icons.send_rounded,
              onPressed: busy
                  ? null
                  : () async {
                      setSheet(() => busy = true);
                      try {
                        await reply(inquiry, controller.text);
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (_) {
                        setSheet(() => busy = false);
                      }
                    },
            ),
            const SizedBox(height: 18),
          ]),
        ),
      ),
    );
  }

  Color _statusColor(BuildContext context, String status) => switch (status) {
        'OPEN' => A2Z.warnOf(context),
        'ANSWERED' => A2Z.okOf(context),
        'CLOSED' => A2Z.ink3Of(context),
        _ => A2Z.inkOf(context),
      };

  String _statusLabel(String status) => switch (status) {
        'OPEN' => 'بانتظار الرد',
        'ANSWERED' => 'تم الرد',
        'CLOSED' => 'مغلق',
        _ => status,
      };

  @override
  Widget build(BuildContext context) {
    final hasSession = context.watch<AppState>().hasServerSession;
    final openCount = inquiries.where((q) => q['status'] == 'OPEN').length;
    final filtered = filter == 'ALL' ? inquiries : inquiries.where((q) => q['status'] == filter).toList();
    return ServerPage(
      title: 'استفسارات العملاء (الخادم)',
      actions: [IconButton(onPressed: loading ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))],
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'الاستفسارات المتصلة تتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        children: [
                          if (loading) const LinearProgressIndicator(),
                          const SizedBox(height: 6),
                          ServerSectionHeader(
                            title: 'استفسارات زبائن فروعك',
                            icon: Icons.forum_outlined,
                            subtitle: 'استفسارات زبائن فروعك ككاشير — ردّ عليها كأن الزبون أمامك، ثم أغلقها بعد المعالجة',
                          ),
                          const SizedBox(height: 10),
                          if (inquiries.isEmpty && !loading && error == null)
                            const ServerEmpty(
                                title: 'لا استفسارات وصلت بعد', sub: 'استفسارات زبائن فروعك ستظهر هنا فور وصولها', icon: Icons.forum_outlined),
                          if (error != null) ServerNotice(message: error!),
                          if (inquiries.isNotEmpty) ...[
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(children: [
                                for (final f in const ['ALL', 'OPEN', 'ANSWERED', 'CLOSED'])
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(end: 6),
                                    child: ChoiceChip(
                                      label: Text(f == 'ALL' ? 'الكل' : _statusLabel(f), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                      selected: filter == f,
                                      onSelected: loading ? null : (v) => setState(() => filter = f),
                                    ),
                                  ),
                              ]),
                            ),
                            const SizedBox(height: 4),
                            Text('مفتوح الآن: $openCount', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                            const SizedBox(height: 8),
                          ],
                          ...filtered.map((q) => _InquiryCard(
                                inquiry: q,
                                onReply: loading ? null : () => showReplySheet(q),
                                onClose: loading || q['status'] == 'CLOSED' ? null : () => closeInquiry(q),
                                statusColor: _statusColor(context, serverText(q, 'status')),
                                statusLabel: _statusLabel(serverText(q, 'status')),
                              )),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
            ),
    );
  }
}

/// بطاقة استفسار واحدة
class _InquiryCard extends StatelessWidget {
  final Map<String, dynamic> inquiry;
  final VoidCallback? onReply;
  final VoidCallback? onClose;
  final Color statusColor;
  final String statusLabel;
  const _InquiryCard({
    required this.inquiry,
    required this.onReply,
    required this.onClose,
    required this.statusColor,
    required this.statusLabel,
  });

  @override
  Widget build(BuildContext context) {
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.person_outline_rounded, size: 15, color: statusColor),
          const SizedBox(width: 6),
          Expanded(
              child: Text(inquiry['customerName']?.toString() ?? 'زبون',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
            child: Text(statusLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: statusColor)),
          ),
        ]),
        ServerInfoRow(label: 'المتجر', value: serverText(inquiry, 'storeName'), icon: Icons.storefront_outlined),
        ServerInfoRow(label: 'هاتف العميل', value: serverText(inquiry, 'customerPhone'), icon: Icons.phone_outlined),
        ServerInfoRow(label: 'التاريخ', value: _trimIso(serverText(inquiry, 'createdAt')), icon: Icons.schedule),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(A2ZRadius.md)),
          child: Text(inquiry['message']?.toString() ?? '',
              style: TextStyle(fontSize: 12.5, height: 1.5, color: A2Z.inkOf(context))),
        ),
        if (inquiry['reply'] != null) ...[
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.reply_rounded, size: 14, color: A2Z.okOf(context)),
            const SizedBox(width: 6),
            Expanded(
                child: Text(inquiry['reply'].toString(),
                    style: TextStyle(fontSize: 12, height: 1.5, color: A2Z.inkSoftOf(context)))),
          ]),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: inquiry['status'] == 'CLOSED' ? null : onReply,
              icon: const Icon(Icons.reply_outlined, size: 16),
              label: const Text('رد', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: A2Z.destructiveOf(context),
                side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.6)),
              ),
              onPressed: onClose,
              icon: const Icon(Icons.check_circle_outline, size: 16),
              label: const Text('إغلاق الاستفسار', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ]),
    );
  }
}
