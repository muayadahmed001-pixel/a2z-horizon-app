// ============================================================
// A2Z HORIZON — أقسام متجر السوق المتصل
// عرض أقسام المتجر النشطة التي تحوي منتجات (GET /market/sections)
// مع عدد المنتجات لكل قسم — لمساعدة العميل على تصفح الكتالوج.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import '../common/server_ui_kit.dart';

/// شاشة أقسام متجر واحد في السوق المتصل
class MarketSectionsView extends StatefulWidget {
  const MarketSectionsView({super.key, this.storeId});
  final String? storeId;
  @override
  State<MarketSectionsView> createState() => _MarketSectionsViewState();
}

class _MarketSectionsViewState extends State<MarketSectionsView> {
  final api = PosMarketApi.instance;
  final storeCtrl = TextEditingController();
  final inquiryCtrl = TextEditingController();
  List<Map<String, dynamic>> sections = [];
  bool loading = false;
  bool sent = false;
  String? error;
  int? account;
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;

  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    if (widget.storeId != null) storeCtrl.text = widget.storeId!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.storeId != null) load();
    });
  }

  @override
  void dispose() {
    storeCtrl.dispose();
    inquiryCtrl.dispose();
    super.dispose();
  }

  /// إرسال استفسار للمتجر (POST /market/inquiry-send) — يصل للكاشير فوراً
  Future<void> sendInquiry() async {
    final message = inquiryCtrl.text.trim();
    if (message.length < 2 || message.length > 500) {
      setState(() => error = 'نص الاستفسار بين 2 و 500 حرف');
      return;
    }
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await api.marketInquirySend(storeCtrl.text.trim(), message);
      if (!sameAccount) return;
      setState(() {
        sent = true;
        inquiryCtrl.clear();
      });
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> load() async {
    final storeId = storeCtrl.text.trim();
    if (storeId.isEmpty) {
      setState(() => error = 'أدخل معرف المتجر');
      return;
    }
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await api.marketSections(storeId);
      if (!sameAccount) return;
      setState(() => sections = serverRows(res['sections']));
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = context.watch<AppState>().hasServerSession;
    return ServerPage(
      title: 'أقسام المتجر',
      actions: [IconButton(onPressed: loading ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))],
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'أقسام المتجر المتصلة تتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      if (loading) const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      ServerSectionHeader(
                        title: 'أقسام المتجر في السوق',
                        icon: Icons.category_outlined,
                        subtitle: 'الأقسام النشطة التي تحوي منتجات متاحة للشراء — حسب ترتيب المتجر',
                      ),
                      const SizedBox(height: 12),
                      ServerCard(
                        child: Column(children: [
                          TextField(
                            controller: storeCtrl,
                            enabled: !loading,
                            decoration: const InputDecoration(
                              labelText: 'معرف المتجر (Store ID)',
                              prefixIcon: Icon(Icons.storefront_outlined),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ServerPrimaryButton(label: 'عرض أقسام المتجر', icon: Icons.category_outlined, onPressed: loading ? null : load),
                        ]),
                      ),
                      if (error != null) ServerNotice(message: error!),
                      if (sections.isEmpty && !loading && error == null && storeCtrl.text.isNotEmpty)
                        const ServerEmpty(title: 'لا أقسام بمنتجات حالياً', sub: 'الأقسام الفارغة لا تُعرض للعميل', icon: Icons.category_outlined),
                      ...sections.map((s) => _SectionTile(section: s)),
                      if (sections.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        ServerCard(
                          child: Column(children: [
                            ServerSectionHeader(
                              title: 'اسأل المتجر',
                              icon: Icons.chat_outlined,
                              subtitle: 'استفسارك يصل لكاشير المتجر مباشرة ويرد عليك في الإشعارات',
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: inquiryCtrl,
                              enabled: !loading,
                              maxLines: 3,
                              minLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'نص الاستفسار (2-500 حرف)',
                                prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
                                alignLabelWithHint: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ServerPrimaryButton(label: 'إرسال الاستفسار للمتجر', icon: Icons.send_rounded, onPressed: loading ? null : sendInquiry),
                            if (sent) const ServerNotice(error: false, message: 'وصل استفسارك للمتجر — سيصلك الرد في الإشعارات'),
                          ]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// بطاقة قسم متجر
class _SectionTile extends StatelessWidget {
  final Map<String, dynamic> section;
  const _SectionTile({required this.section});

  @override
  Widget build(BuildContext context) {
    return ServerCard(
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
          child: Text(section['emoji']?.toString() ?? '📦', style: const TextStyle(fontSize: 20)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(section['name']?.toString() ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
            Text('${serverText(section, 'productsCount')} منتجاً متاحاً · ترتيب ${serverText(section, 'sortIndex')}',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, size: 20, color: A2Z.ink3Of(context)),
      ]),
    );
  }
}
