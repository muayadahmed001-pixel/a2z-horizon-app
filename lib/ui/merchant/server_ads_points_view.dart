// ============================================================
// A2Z HORIZON — النقاط والإعلانات الخادمية للتاجر
// تغطي: points-wallet / ads-list / points-buy-review / points-buy-v1 /
// ad-save-review / ad-save-v1 / ad-pause / ad-operation-status —
// شراء النقاط بمعاينة موقعة ثم تنفيذ بمفتاحها، وإنشاء إعلان
// الدولة بالمدة (1/3/7/30) وخصم النقاط.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import '../customer/server_market_view.dart' show serverSelect;
import 'server_merchant_shared.dart';

class ServerAdsPointsView extends StatefulWidget {
  const ServerAdsPointsView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<ServerAdsPointsView> createState() => _ServerAdsPointsViewState();
}

class _ServerAdsPointsViewState extends State<ServerAdsPointsView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;

  String tab = 'wallet'; // wallet | ads
  Map<String, dynamic>? walletRes, adsRes;
  String? opKey;
  Map<String, dynamic>? lastReceipt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  List<Map<String, dynamic>> get history =>
      walletRes == null ? <Map<String, dynamic>>[] : serverRows(walletRes!['wallet']?['history']);
  List<Map<String, dynamic>> get ads =>
      adsRes == null ? <Map<String, dynamic>>[] : serverRows(adsRes!['ads']);

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    if (store != null) await fetchTab();
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      walletRes = null;
      adsRes = null;
      opKey = null;
      lastReceipt = null;
    });
    await run(fetchTab);
  }

  Future<void> fetchTab() async {
    if (store == null) return;
    if (tab == 'wallet') {
      final res = await api.pointsWallet(store!.id);
      if (sessionValid) setState(() => walletRes = res);
    } else {
      final res = await api.adsList(store!.id);
      if (sessionValid) setState(() => adsRes = res);
    }
  }

  // ================== شراء النقاط ==================
  Future<void> _buyPoints() async {
    if (store == null) return;
    final points = await showDialog<int>(
      context: context,
      builder: (_) => const _BuyPointsDialog(),
    );
    if (points == null || points <= 0 || !mounted) return;
    await run(() async {
      final review = await api.pointsBuyReview(storeId: store!.id, points: points);
      if (!sessionValid) return;
      final r = review['review'] is Map ? Map<String, dynamic>.from(review['review'] as Map) : <String, dynamic>{};
      final price = serverMoney(r['priceYer']);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('معاينة شراء النقاط', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$points نقطة إعلانية', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              const SizedBox(height: 6),
              Text('السعر: $price ريال يمني (من جيب اليمن الشخصي)', style: const TextStyle(fontSize: 13)),
              Text('الرصيد بعد الشراء: ${serverMoney(r['pointsBefore'])} + $points = ${serverMoney((num.tryParse('${r['pointsBefore'] ?? 0}') ?? 0) + points)}', style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 8),
              const Text('لا حركة مالية قبل التنفيذ — يُنفّذ بمفتاح المعاينة نفسه', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('تنفيذ الشراء', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final key = serverText(review, 'idempotencyKey');
      final res = await api.pointsBuyV1(
        storeId: store!.id,
        points: points,
        quoteToken: serverText(review, 'quoteToken'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        lastReceipt = res;
      });
      await fetchTab();
    });
  }

  // ================== إنشاء إعلان ==================
  Future<void> _createAd() async {
    if (store == null) return;
    final input = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AdForm(),
    );
    if (input == null || !mounted) return;
    await run(() async {
      final review = await api.adSaveReview(
        storeId: store!.id,
        title: input['title'] as String,
        body: input['body'] as String,
        durationDays: input['durationDays'] as int,
      );
      if (!sessionValid) return;
      final r = review['review'] is Map ? Map<String, dynamic>.from(review['review'] as Map) : <String, dynamic>{};
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('معاينة الإعلان', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('«${input['title']}»', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              if ((input['body'] as String).isNotEmpty) Text(input['body'] as String, style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 6),
              Text('التكلفة: ${serverMoney(r['pointsCost'])} نقطة — من رصيد ${serverMoney(r['pointsBefore'])}'),
              Text('الاستهداف: الدولة المسجلة حصراً — المدة ${input['durationDays']} يوماً', style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 8),
              const Text('يُخصم من رصيد النقاط عند التنفيذ بمفتاح المعاينة', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('نشر الإعلان', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final key = serverText(review, 'idempotencyKey');
      final res = await api.adSaveV1(
        storeId: store!.id,
        title: input['title'] as String,
        body: input['body'] as String,
        durationDays: input['durationDays'] as int,
        quoteToken: serverText(review, 'quoteToken'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        lastReceipt = res;
      });
      await fetchTab();
    });
  }

  Future<void> _pauseAd(Map<String, dynamic> ad) async {
    if (store == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إيقاف الإعلان', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('«${serverText(ad, 'title')}» — يمكن إيقاف إعلان نشط فقط.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إيقاف', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      final key = MerchantApi.newKey();
      final res = await api.adPause(id: serverText(ad, 'id'), storeId: store!.id, idempotencyKey: key);
      if (!mounted) return;
      setState(() {
        opKey = key;
        lastReceipt = res;
      });
      await fetchTab();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    final wallet = walletRes?['wallet'] is Map ? Map<String, dynamic>.from(walletRes!['wallet'] as Map) : null;
    final serviceConfigured = walletRes?['serviceConfigured'] == true;
    return ServerPage(
      title: 'الإعلانات بالنقاط (خادمية)',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: store != null && tab == 'ads'
          ? FloatingActionButton.extended(
              onPressed: busy || !serviceConfigured ? null : _createAd,
              icon: const Icon(Icons.campaign_rounded),
              label: const Text('إعلان جديد', style: TextStyle(fontWeight: FontWeight.w900)),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                if (opKey != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: api.adOperationStatus,
                    title: 'عملية نقاط/إعلان',
                    receiptSummary: (r) => r['operation'] == 'merchant/points-buy-v1'
                        ? 'شُرحت ${r['bought']} نقطة — الرصيد ${r['balance']} — قيد ${r['entryNumber']}'
                        : r['adId'] != null
                            ? 'الإعلان ${r['adId']} — ${r['status']} — التكلفة ${r['cost']} نقطة'
                            : 'تمت العملية',
                    onResolved: () {},
                  ),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                if (walletRes != null && !serviceConfigured)
                  ServerNotice(
                    message: 'خدمة الإعلان الموثقة غير مفعلة من الإدارة حالياً — الشراء والنشر متوقفان حتى التفعيل',
                    error: false,
                  ),
                serverSelect(
                  context,
                  'التبويب',
                  tab,
                  const {'wallet': 'محفظة النقاط', 'ads': 'إعلانات المتجر'},
                  busy ? null : (v) => run(() async {
                        if (v == null) return;
                        setState(() => tab = v);
                        await fetchTab();
                      }),
                  Icons.campaign_outlined,
                ),
                const SizedBox(height: 14),
                if (store != null) ...(tab == 'wallet' ? _walletBody(wallet) : _adsBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _walletBody(Map<String, dynamic>? wallet) {
    return [
      const ServerSectionHeader(
        title: 'محفظة النقاط الإعلانية',
        icon: Icons.stars_rounded,
        subtitle: 'نقاط ترويجية مستقلة عن أرصدة العملاء — متاجر اليمن حصراً حالياً',
      ),
      const SizedBox(height: 8),
      if (wallet == null && !busy)
        const ServerEmpty(title: 'لا توجد محفظة نقاط بعد', icon: Icons.stars_outlined)
      else if (wallet != null) ...[
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: A2Z.goldGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.stars_rounded, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    wallet['verified'] == true ? '${wallet['balancePoints'] ?? 0} نقطة' : 'محفظة بحاجة مطابقة قيود',
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 22, color: A2Z.inkOf(context)),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              ServerInfoRow(label: 'إجمالي المشترى', value: '${wallet['totalBought'] ?? 0}', icon: Icons.shopping_bag_outlined),
              ServerInfoRow(label: 'إجمالي الإنفاق', value: '${wallet['totalSpent'] ?? 0}', icon: Icons.trending_down_rounded),
              ServerInfoRow(
                label: 'الحالة',
                value: wallet['verified'] == true ? 'موثقة قيدياً — متاحة للاستخدام' : 'غير قابلة للاستخدام',
                valueColor: wallet['verified'] == true ? A2Z.okOf(context) : A2Z.warnOf(context),
                icon: Icons.verified_outlined,
              ),
              const SizedBox(height: 10),
              ServerPrimaryButton(
                label: 'شراء نقاط (بمعاينة موقعة)',
                icon: Icons.add_card_rounded,
                onPressed: busy || wallet['verified'] != true ? null : _buyPoints,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ServerSectionHeader(title: 'سجل النقاط (آخر 100)', icon: Icons.history_rounded, subtitle: 'شراء وإنفاق إعلانات بالنقاط'),
        const SizedBox(height: 4),
        if (history.isEmpty) const ServerEmpty(title: 'لا توجد حركات نقاط', icon: Icons.history_rounded),
        ...history.map((h) {
          final buy = serverText(h, 'kind') == 'BUY';
          final delta = serverInt(h['delta']);
          return ServerCard(
            child: Row(children: [
              Icon(buy ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded,
                  size: 20, color: buy ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(serverText(h, 'note').isEmpty ? (buy ? 'شراء نقاط' : 'إنفاق إعلان') : serverText(h, 'note'),
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context))),
                  Text(serverText(h, 'createdAt').split('T').first,
                      style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                ]),
              ),
              Text(delta > 0 ? '+$delta' : '$delta', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: buy ? A2Z.okOf(context) : A2Z.destructiveOf(context))),
            ]),
          );
        }),
      ],
    ];
  }

  List<Widget> _adsBody() {
    return [
      const ServerSectionHeader(
        title: 'إعلانات متجري',
        icon: Icons.campaign_rounded,
        subtitle: 'استهداف الدولة المسجلة — النقاط تُخصم عند النشر',
      ),
      const SizedBox(height: 4),
      if (ads.isEmpty && !busy) const ServerEmpty(title: 'لا توجد إعلانات بعد', icon: Icons.campaign_outlined),
      ...ads.map((a) {
        final status = serverText(a, 'status');
        final serving = a['serving'] == true;
        final statusLabel = const {
          'ACTIVE': 'نشط',
          'PAUSED': 'موقوف',
          'ENDED': 'منتهي',
        }[status] ??
            status;
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.campaign_rounded, size: 16, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(serverText(a, 'title'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)))),
                StatusChip(serving ? 'يُعرض' : statusLabel, tone: serving ? 'ok' : (status == 'PAUSED' ? 'warn' : 'mute'), small: true),
              ]),
              const SizedBox(height: 6),
              if (serverText(a, 'body').isNotEmpty) ServerInfoRow(label: 'النص', value: serverText(a, 'body'), icon: Icons.notes_outlined),
              ServerInfoRow(label: 'التكلفة', value: '${a['costPoints'] ?? 0} نقطة', icon: Icons.stars_outlined),
              ServerInfoRow(label: 'المدة', value: '${a['durationDays'] ?? 0} يوماً', icon: Icons.timer_outlined),
              ServerInfoRow(label: 'البداية', value: serverText(a, 'startsAt').split('T').first, icon: Icons.event_rounded),
              ServerInfoRow(label: 'النهاية', value: serverText(a, 'endsAt').split('T').first, icon: Icons.event_busy_rounded),
              ServerInfoRow(label: 'مشاهدات', value: '${a['viewsCount'] ?? 0}', icon: Icons.visibility_outlined),
              ServerInfoRow(label: 'نقرات', value: '${a['clicksCount'] ?? 0}', icon: Icons.touch_app_outlined),
              ServerInfoRow(label: 'زيارات المتجر', value: '${a['storeVisitsCount'] ?? 0}', icon: Icons.storefront_outlined),
              if (a['deliveryVerified'] != true)
                ServerInfoRow(label: 'التمويل', value: 'بحاجة تحقق قيدي', valueColor: A2Z.warnOf(context), icon: Icons.help_outline_rounded),
              const SizedBox(height: 8),
              if (status == 'ACTIVE')
                ServerSecondaryButton(
                  label: 'إيقاف الإعلان',
                  icon: Icons.pause_circle_outline_rounded,
                  onPressed: busy ? null : () => _pauseAd(a),
                ),
            ],
          ),
        );
      }),
    ];
  }
}

class _BuyPointsDialog extends StatefulWidget {
  const _BuyPointsDialog();

  @override
  State<_BuyPointsDialog> createState() => _BuyPointsDialogState();
}

class _BuyPointsDialogState extends State<_BuyPointsDialog> {
  int points = 100;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('شراء نقاط إعلانية', style: TextStyle(fontWeight: FontWeight.w900)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$points نقطة', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 22)),
          Slider(
            value: points.toDouble(),
            min: 50,
            max: 5000,
            divisions: 99,
            label: '$points',
            onChanged: (v) => setState(() => points = v.round()),
          ),
          const Text('السعر النهائي يحدده الخادم في المعاينة الموقعة', style: TextStyle(fontSize: 11, color: Colors.grey)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () => Navigator.pop(context, points),
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('معاينة الشراء', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

class _AdForm extends StatefulWidget {
  const _AdForm();

  @override
  State<_AdForm> createState() => _AdFormState();
}

class _AdFormState extends State<_AdForm> {
  final title = TextEditingController(), body = TextEditingController();
  int duration = 7;

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('إعلان جديد', style: TextStyle(fontWeight: FontWeight.w900)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: title, maxLength: 90, decoration: const InputDecoration(labelText: 'عنوان الإعلان * (حتى 90 حرفاً)', prefixIcon: Icon(Icons.title_rounded))),
          const SizedBox(height: 8),
          TextField(controller: body, maxLength: 200, decoration: const InputDecoration(labelText: 'نص الإعلان (حتى 200 حرف)', prefixIcon: Icon(Icons.notes_outlined))),
          const SizedBox(height: 12),
          const Text('المدة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
          Wrap(
            spacing: 8,
            children: [
              for (final d in const [1, 3, 7, 30])
                ChoiceChip(
                  label: Text('$d ${d == 1 ? 'يوم' : d == 2 ? 'يومان' : d <= 10 ? 'أيام' : 'يوماً'}'),
                  selected: duration == d,
                  onSelected: (_) => setState(() => duration = d),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (title.text.trim().isEmpty) return;
            Navigator.pop(context, {
              'title': title.text.trim(),
              'body': body.text.trim(),
              'durationDays': duration,
            });
          },
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('معاينة الإعلان', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}
