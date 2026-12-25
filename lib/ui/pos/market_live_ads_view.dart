// ============================================================
// A2Z HORIZON — إعلانات السوق الحية (إعلانات مدفوعة بنقاط المتاجر)
// عرض الإعلانات النشطة الممولة لبلد المستخدم المسجل مع المتجر
// المعلن وتفاصيل التتبع (مشاهدات/نقرات/زيارات) — عرض فقط هنا؛
// التتبع (ad-track) في مسار آخر مخصص.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import '../common/server_ui_kit.dart';

/// شاشة الإعلانات الحية في السوق المتصل
class MarketLiveAdsView extends StatefulWidget {
  const MarketLiveAdsView({super.key});
  @override
  State<MarketLiveAdsView> createState() => _MarketLiveAdsViewState();
}

class _MarketLiveAdsViewState extends State<MarketLiveAdsView> {
  final api = PosMarketApi.instance;
  List<Map<String, dynamic>> ads = [];
  bool serviceAvailable = false;
  bool loading = false;
  String? error;
  String targeting = '';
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

  Future<void> load() async {
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await api.liveAds();
      if (!sameAccount) return;
      setState(() {
        ads = serverRows(res['ads']);
        serviceAvailable = res['serviceAvailable'] == true;
        targeting = serverText(res, 'targeting');
      });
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
      title: 'إعلانات السوق الحية',
      actions: [IconButton(onPressed: loading ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))],
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'إعلانات السوق المتصلة تتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: RefreshIndicator(
                    onRefresh: load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                        if (loading) const LinearProgressIndicator(),
                        const SizedBox(height: 6),
                        ServerSectionHeader(
                          title: 'إعلانات ممولة الآن في بلدك',
                          icon: Icons.campaign_outlined,
                          subtitle: serviceAvailable
                              ? 'متاجر بلدك تعلن بعملات النقاط — الترتيب حسب قيمة العرض ثم الأحدث'
                              : 'خدمة الإعلانات غير متاحة حالياً؛ أعد المحاولة لاحقاً',
                        ),
                        const SizedBox(height: 12),
                        if (!serviceAvailable && !loading && error == null)
                          const ServerEmpty(title: 'لا إعلانات متاحة الآن', sub: 'قد تكون الخدمة متوقفة مؤقتاً أو لا إعلانات ممولة في بلدك', icon: Icons.campaign_outlined),
                        if (error != null) ServerNotice(message: error!),
                        ...ads.map((ad) => _AdCard(ad: ad)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// بطاقة إعلان حي
class _AdCard extends StatelessWidget {
  final Map<String, dynamic> ad;
  const _AdCard({required this.ad});

  @override
  Widget build(BuildContext context) {
    final media = serverText(ad, 'mediaPath');
    final mediaKind = serverText(ad, 'mediaKind');
    return ServerCard(
      borderColor: A2Z.gold.withValues(alpha: 0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: A2Z.gold.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.campaign_rounded, size: 13, color: A2Z.goldDark),
              const SizedBox(width: 4),
              Text('إعلان ممول', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: A2Z.goldDark)),
            ]),
          ),
          const SizedBox(width: 8),
          Expanded(
              child: Text(ad['title']?.toString() ?? '',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)))),
        ]),
        if (media.isNotEmpty && mediaKind == 'image')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(A2ZRadius.md),
              child: Image.network(media, height: 150, width: double.infinity, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        if (ad['body'] != null && ad['body'].toString().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(ad['body'].toString(), style: TextStyle(fontSize: 12.5, height: 1.5, color: A2Z.inkSoftOf(context))),
          ),
        const SizedBox(height: 8),
        ServerInfoRow(label: 'المتجر المعلن', value: serverText(ad, 'storeName'), icon: Icons.storefront_outlined),
        ServerInfoRow(label: 'حالة المتجر', value: ad['storeOpen'] == true ? 'مفتوح' : 'متوقف', valueColor: ad['storeOpen'] == true ? A2Z.okOf(context) : A2Z.ink3Of(context)),
        ServerInfoRow(label: 'المشاهدات', value: serverText(ad, 'viewsCount'), icon: Icons.visibility_outlined),
        ServerInfoRow(label: 'النقرات', value: serverText(ad, 'clicksCount'), icon: Icons.touch_app_outlined),
        ServerInfoRow(label: 'زيارات المتجر', value: serverText(ad, 'storeVisitsCount'), icon: Icons.store_outlined),
        ServerInfoRow(label: 'النطاق', value: '${serverText(ad, 'scopeType')} ${serverText(ad, 'scopeName')}'.trim(), icon: Icons.public_outlined),
        ServerInfoRow(label: 'ينتهي', value: serverText(ad, 'endsAt'), icon: Icons.schedule),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('إعلان ${shortRef(serverText(ad, 'id'))} · ${serverText(ad, 'status')}',
              style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
        ),
      ]),
    );
  }
}
