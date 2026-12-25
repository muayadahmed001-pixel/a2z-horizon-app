// ============================================================
// A2Z HORIZON — محادثة المتاجر الموثقة (finance store-chat-* الخادمية)
// العميل يتحدث مع متجر (خيط مطبوع: نص + خصومات مخصصة)، وصاحب المتجر
// يفتح صندوق الوارد ويرد على خيوط عملائه. رسائل موثقة بتدمير متعمد.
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

String _couponStatusAr(String s) => {
      'ACTIVE': 'خصم نشط',
      'REDEEMED': 'مستخدم',
      'REVOKED': 'مسحوب',
      'EXPIRED': 'منتهي',
      'UNAVAILABLE': 'غير متاح',
    }[s] ??
    s;

class StoreChatServerView extends StatefulWidget {
  const StoreChatServerView({super.key});

  @override
  State<StoreChatServerView> createState() => _StoreChatServerViewState();
}

class _StoreChatServerViewState extends State<StoreChatServerView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> stores = [];

  // الخيط المفتوح
  String? storeId, customerId;
  Map<String, dynamic>? thread;
  final messageCtrl = TextEditingController();

  // صندوق الوارد (لصاحب المتجر)
  final inboxStoreCtrl = TextEditingController();
  List<Map<String, dynamic>> inbox = [];

  // مراقبة نتيجة عملية غير مؤكدة + تحديث دوري للخيط
  Timer? _watchTimer, _refreshTimer;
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
    _refreshTimer?.cancel();
    messageCtrl.dispose();
    inboxStoreCtrl.dispose();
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

  Future<void> load() => run(() async {
        final res = await CustomerFinApi.marketStores();
        if (!mounted) return;
        setState(() {
          stores = serverRows(res['stores']);
          loading = false;
        });
      });

  Future<Map<String, dynamic>> _fetchThread(String sid, String? cid) async {
    try {
      return await CustomerFinApi.storeChatTypedThread(storeId: sid, customerId: cid);
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) rethrow;
      // الخيط المطبوع قد يفشل في قراءة الخصومات — اسقط للخيط النصي الموثق
      return await CustomerFinApi.storeChatThread(storeId: sid, customerId: cid);
    }
  }

  Future<void> openThread(String sid, {String? cid}) => run(() async {
        final res = await _fetchThread(sid, cid);
        if (!mounted) return;
        setState(() {
          storeId = sid;
          customerId = cid;
          thread = res;
        });
        _startThreadRefresh();
      });

  void _startThreadRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshThread());
  }

  Future<void> _refreshThread() async {
    if (storeId == null || !mounted) return;
    try {
      final res = await _fetchThread(storeId!, customerId);
      if (!mounted) return;
      setState(() => thread = res);
    } catch (_) {
      // فشل صامت — تحديث قادم
    }
  }

  Future<void> send() => run(() async {
        if (storeId == null) throw 'اختر متجراً أولاً';
        if (messageCtrl.text.trim().isEmpty) throw 'اكتب رسالتك';
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.storeChatSend(
            storeId: storeId!,
            body: messageCtrl.text.trim(),
            customerId: customerId,
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key); // إرسال غير مؤكد — راقب المفتاح
          rethrow;
        }
        messageCtrl.clear();
        _watchOp(key);
        await _refreshThread();
      });

  Future<void> loadInbox() => run(() async {
        final sid = inboxStoreCtrl.text.trim();
        if (sid.isEmpty) throw 'أدخل معرّف متجرك';
        final res = await CustomerFinApi.storeChatInbox(sid);
        if (!mounted) return;
        setState(() => inbox = serverRows(res['items']));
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
      final st = await CustomerFinApi.storeChatOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'محادثة المتاجر الموثقة',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'محادثة المتاجر تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'محادثة المتاجر الموثقة',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.storefront_outlined), text: 'محادثاتي مع المتاجر'),
                Tab(icon: Icon(Icons.inbox_outlined), text: 'صندوق المتجر'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(children: [_customerTab(context), _ownerTab(context)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _customerTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'اختر متجراً للمحادثة',
            icon: Icons.storefront_outlined,
            subtitle: 'محادثة موثقة — الرسائل تُحذف تلقائياً بعد أسبوع'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (stores.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد متاجر نشطة', icon: Icons.storefront_outlined),
        if (thread != null) _threadCard(context),
        if (_watchKey != null) _opBanner(context),
        for (final s in stores.where((s) => (s['productsCount'] as num? ?? 0) >= 0).take(30))
          ServerCard(
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.storefront_outlined, size: 19, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(serverText(s, 'name'),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                      Text('${serverText(s, 'city')} · ${serverText(s, 'currency')}',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: busy || storeId == serverText(s, 'id')
                      ? null
                      : () => openThread(serverText(s, 'id')),
                  child: const Text('فتح المحادثة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _threadCard(BuildContext context) {
    final items = serverRows(thread?['items']);
    final me = context.read<AppState>().me;
    final isMerchantViewer = customerId != null;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.chat_outlined, size: 18, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('الخيط ${serverText(thread ?? {}, 'threadKey')}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
              ),
              IconButton(
                tooltip: 'إغلاق الخيط',
                onPressed: () {
                  _refreshTimer?.cancel();
                  setState(() {
                    storeId = null;
                    customerId = null;
                    thread = null;
                  });
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (serverText(thread ?? {}, 'storeCurrency').isNotEmpty)
            ServerInfoRow(label: 'عملة المتجر الحالية', value: serverText(thread ?? {}, 'storeCurrency')),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text('لا توجد رسائل بعد — ابدأ المحادثة',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
          for (final m in items)
            _messageTile(context, m, isMerchantViewer: isMerchantViewer, meRole: me?.role ?? 'CLIENT'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: messageCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'اكتب رسالتك (حتى 1000 حرف)',
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'إرسال',
                onPressed: busy ? null : send,
                icon: const Icon(Icons.send_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _messageTile(BuildContext context, Map<String, dynamic> m,
      {required bool isMerchantViewer, required String meRole}) {
    final role = serverText(m, 'senderRole');
    final mine = !isMerchantViewer && role == 'CUSTOMER' ||
        isMerchantViewer && role == 'MERCHANT';
    final coupon = m['coupon'] is Map ? Map<String, dynamic>.from(m['coupon']) : null;
    return Align(
      alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: mine ? A2Z.primaryOf(context).withValues(alpha: 0.12) : A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(A2ZRadius.md),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(role == 'CUSTOMER' ? 'عميل' : 'متجر',
                style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            if (serverText(m, 'body').isNotEmpty)
              Text(serverText(m, 'body'),
                  style: TextStyle(fontSize: 12.5, color: A2Z.inkOf(context), height: 1.4)),
            if (coupon != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.local_offer_outlined, size: 15, color: A2Z.warnOf(context)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                              'خصم ${serverMoney(coupon['amount'])} ${serverText(coupon, 'currency')} · ${_couponStatusAr(serverText(coupon, 'status'))}',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  color: A2Z.inkOf(context))),
                        ),
                      ],
                    ),
                    ServerInfoRow(label: 'الحد الأدنى للطلب', value: serverMoney(coupon['minOrder'])),
                    ServerInfoRow(label: 'ينتهي', value: serverDate(serverText(coupon, 'expiresAt'))),
                    if (coupon['code'] != null)
                      SelectableText('كود: ${serverText(coupon, 'code')}',
                          style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: A2Z.goldDark)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 2),
            Text(serverDate(serverText(m, 'createdAt')),
                style: TextStyle(fontSize: 9, color: A2Z.ink3Of(context))),
          ],
        ),
      ),
    );
  }

  Widget _ownerTab(BuildContext context) {
    final me = context.read<AppState>().me;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ServerSectionHeader(
          title: 'صندوق ورد متجرك',
          icon: Icons.inbox_outlined,
          subtitle: me?.role == 'AGENT'
              ? 'هذا الصندوق لأصحاب المتاجر — استخدم تبويب المحادثات كعميل'
              : 'أدخل معرّف متجرك لعرض خيوط العملاء الواردة والرد عليها',
        ),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: inboxStoreCtrl,
                      decoration: InputDecoration(
                        labelText: 'معرّف المتجر (storeId)',
                        prefixIcon: const Icon(Icons.storefront_outlined),
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'جلب الوارد',
                    onPressed: busy ? null : loadInbox,
                    icon: const Icon(Icons.inbox_outlined),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (inbox.isEmpty && !loading && inboxStoreCtrl.text.isNotEmpty)
          const ServerEmpty(title: 'لا توجد رسائل واردة', icon: Icons.inbox_outlined),
        for (final item in inbox)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.person_outline, size: 16, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('عميل ${serverText(item, 'customerId')}',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                    ),
                  ],
                ),
                if (serverText(item, 'lastBody').isNotEmpty)
                  Text(serverText(item, 'lastBody'),
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ServerInfoRow(label: 'آخر رسالة', value: serverDate(serverText(item, 'lastAt'))),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => openThread(inboxStoreCtrl.text.trim(), cid: serverText(item, 'customerId')),
                  icon: const Icon(Icons.open_in_new_outlined, size: 16),
                  label: const Text('فتح الخيط والرد', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              ],
            ),
          ),
        if (_watchKey != null) _opBanner(context),
      ],
    );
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
                child: Text('مراقبة نتيجة الإرسال',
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
              value: found ? 'قُبلت الرسالة (وُجد الإيصال)' : 'قيد التحقق التلقائي…',
              valueColor: found ? A2Z.okOf(context) : A2Z.warnOf(context)),
        ],
      ),
    );
  }
}
