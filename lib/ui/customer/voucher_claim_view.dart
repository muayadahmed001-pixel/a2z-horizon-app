// ============================================================
// A2Z HORIZON — استبدال القسائم (العميل — مسار finance/voucher-claim)
// مطالبة قسيمة برمزها (A2Z-XXXXXXXX): تُربط بحسابك وتعرض قيمتها
// المتبقية وعملتها وسر انتهائها — لا إيداع نقدي.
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

/// نوع القسيمة بالعربية — القيم الموثقة في مخطط الخادم.
String _voucherKindAr(String s) => {
      'RANDOM': 'عشوائية',
      'CUSTOM': 'مخصصة',
      'MARKETING': 'تسويقية',
    }[s] ??
    s;

/// حالة القسيمة بالعربية — القيم الموثقة في مخطط الخادم.
String _voucherStatusAr(String s) => {
      'ACTIVE': 'نشطة',
      'PARTIAL': 'مستخدمة جزئياً',
      'REDEEMED': 'مستخدمة',
      'CANCELLED': 'ملغاة',
      'EXPIRED': 'منتهية',
    }[s] ??
    s;

class VoucherClaimView extends StatefulWidget {
  const VoucherClaimView({super.key});

  @override
  State<VoucherClaimView> createState() => _VoucherClaimViewState();
}

class _VoucherClaimViewState extends State<VoucherClaimView> {
  bool loading = false, busy = false;
  String? error;

  final codeCtrl = TextEditingController();
  Map<String, dynamic>? result;

  // مراقبة نتيجة عملية غير مؤكدة
  Timer? _watchTimer;
  String? _watchKey;
  Map<String, dynamic>? _watchStatus;

  @override
  void dispose() {
    _watchTimer?.cancel();
    codeCtrl.dispose();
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

  Future<void> claim() => run(() async {
        final code = codeCtrl.text.trim().toUpperCase();
        if (code.isEmpty) throw 'أدخل رمز القسيمة (مثال: A2Z-XXXXXXXX)';
        final key = ApiClient.generateIdempotencyKey();
        try {
          final res = await CustomerFinApi.voucherClaim(code, idempotencyKey: key);
          if (!mounted) return;
          setState(() => result = res);
          _watchOp(key);
          codeCtrl.clear();
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key); // نتيجة غير مؤكدة — راقب المفتاح
          rethrow;
        }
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
      final st = await CustomerFinApi.financeOperationStatus(_watchKey!);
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
        title: 'استبدال القسائم',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'استبدال القسائم يعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return ServerPage(
      title: 'استبدال القسائم',
      body: RefreshIndicator(
        onRefresh: () async {},
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const ServerSectionHeader(
                title: 'مطالبة قسيمة',
                icon: Icons.redeem_outlined,
                subtitle: 'الرمز بصيغة A2Z-XXXXXXXX — تُربط القسيمة بحسابك عند المطالبة'),
            const SizedBox(height: 12),
            if (error != null) ServerNotice(message: error!),
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'رمز القسيمة',
                      prefixIcon: const Icon(Icons.redeem_outlined),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ServerPrimaryButton(
                    label: 'مطالبة القسيمة',
                    icon: Icons.card_membership_outlined,
                    onPressed: busy ? null : claim,
                  ),
                ],
              ),
            ),
            if (_watchKey != null) _opBanner(context),
            if (result != null) _resultCard(context),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _resultCard(BuildContext context) {
    final voucher = result!['voucher'] is Map ? Map<String, dynamic>.from(result!['voucher']) : null;
    final receipt =
        result!['operationReceipt'] is Map ? Map<String, dynamic>.from(result!['operationReceipt']) : null;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: 'تفاصيل القسيمة المطالبة', icon: Icons.card_membership_outlined),
          const SizedBox(height: 8),
          if (voucher != null) ...[
            ServerInfoRow(label: 'النوع', value: _voucherKindAr(serverText(voucher, 'kind'))),
            ServerInfoRow(label: 'الحالة', value: _voucherStatusAr(serverText(voucher, 'status'))),
            ServerInfoRow(
                label: 'القيمة', value: '${serverMoney(voucher['amount'])} ${serverText(voucher, 'currency')}'),
            ServerInfoRow(
                label: 'المستخدم', value: '${serverMoney(voucher['usedAmount'])} ${serverText(voucher, 'currency')}'),
            ServerInfoRow(
                label: 'المتبقي', value: serverMoney(voucher['remaining']), valueColor: A2Z.okOf(context)),
            ServerInfoRow(label: 'ينتهي', value: serverDate(serverText(voucher, 'expiresAt'))),
            if (voucher['storeId'] != null && serverText(voucher, 'storeId').isNotEmpty)
              ServerInfoRow(label: 'المتجر', value: serverText(voucher, 'storeId')),
          ],
          if (receipt != null) ...[
            const SizedBox(height: 8),
            ServerInfoRow(label: 'نوع الإيصال', value: serverText(receipt, 'kind')),
            ServerInfoRow(label: 'حالة القسيمة', value: _voucherStatusAr(serverText(receipt, 'status'))),
            const ServerNotice(
                message: 'المطالبة تربط القسيمة بحسابك — الاستخدام عند الشراء من متجرها، وليست رصيداً نقدياً.',
                error: false),
          ],
        ],
      ),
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
                child: Text('مراقبة نتيجة المطالبة',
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
              value: found ? 'وُجد إيصال المطالبة' : 'قيد التحقق التلقائي…',
              valueColor: found ? A2Z.okOf(context) : A2Z.warnOf(context)),
          if (found) ServerInfoRow(label: 'العملية', value: serverText(st!, 'operation'), icon: Icons.swap_horiz_rounded),
        ],
      ),
    );
  }
}
