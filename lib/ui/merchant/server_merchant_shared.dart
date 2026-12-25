// ============================================================
// A2Z HORIZON — عناصر مشتركة لشاشات التاجر المتصلة بالخادم
// (منتقي المتجر من my-stores، بانر حالة العملية مع تحديث تلقائي،
//  مكس الخدمة busy/error وتحقق الجلسة) — بنمط server_inventory_view.
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../customer/server_market_view.dart' show serverSelect;

/// صف متجر خادمي جاهز للاستخدام.
class ServerStoreRow {
  final Map<String, dynamic> row;
  ServerStoreRow(this.row);
  String get id => serverText(row, 'id');
  String get branchWalletId => serverText(row, 'branchId');
  String get name => serverText(row, 'name');
  String get currency => serverText(row, 'currency');
  String get branchName => serverText(row, 'branchName');
}

/// حوّل استجابة my-stores إلى صفوف متاجر مختارة.
List<ServerStoreRow> merchantStoresOf(Map<String, dynamic> res) =>
    serverRows(res['stores']).map(ServerStoreRow.new).toList();

/// منتقي متجر خادمي — قائمة منسدلة بكل متاجر شجرتي.
class MerchantStorePicker extends StatelessWidget {
  final List<ServerStoreRow> stores;
  final String? selected;
  final ValueChanged<ServerStoreRow>? onChanged;
  final String label;
  const MerchantStorePicker({
    super.key,
    required this.stores,
    required this.selected,
    this.onChanged,
    this.label = 'المتجر',
  });

  @override
  Widget build(BuildContext context) {
    if (stores.isEmpty) {
      return ServerEmpty(
        title: 'لا توجد متاجر ضمن شجرتك التجارية',
        sub: 'افتح مركزاً تجارياً أولاً ثم عد إلى هذه الشاشة',
        icon: Icons.storefront_outlined,
      );
    }
    final map = <String, String>{
      for (final s in stores) s.id: '${s.name} — ${s.branchName}',
    };
    final current = stores.any((s) => s.id == selected) ? selected : null;
    return serverSelect(
      context,
      label,
      current,
      map,
      onChanged == null
          ? null
          : (v) {
              if (v == null) return;
              final s = stores.firstWhere((x) => x.id == v, orElse: () => stores.first);
              onChanged!(s);
            },
      Icons.storefront_outlined,
    );
  }
}

// ============================================================
// مكس الشاشات الخادمية: إدارة busy/error + تحقق جلسة الحساب
// ============================================================
mixin MerchantServerScreenState<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? error;
  String? notice;
  int? _account;

  @override
  void initState() {
    super.initState();
    _account = context.read<AppState>().me?.id;
  }

  /// الجلسة ما زالت لنفس الحساب الذي فتح الشاشة.
  bool get sessionValid =>
      mounted && _account != null && context.read<AppState>().me?.id == _account;

  /// تنفيذ عملية مع حالة انتظار والتقاط الخطأ للعرض.
  Future<void> run(Future<void> Function() body) async {
    if (busy || !sessionValid) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await body();
    } catch (e) {
      if (sessionValid) setState(() => error = e is ApiException ? e.message : e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// رسالة خطأ خادمية مقروءة.
  String serverError(Object e) => e is ApiException ? e.message : e.toString();
}

// ============================================================
// بانر حالة العملية: مفتاح + حالة + تحديث يدوي + استطلاع تلقائي
// ============================================================
/// بانر عملية معلقة/مكتملة — يستطلع statusFn كل 6 ثوان حتى found:true.
class MerchantOpBanner extends StatefulWidget {
  final String operationKey;
  final Future<Map<String, dynamic>> Function(String key) statusFn;
  final String title;
  final String Function(Map<String, dynamic> receipt) receiptSummary;
  final VoidCallback? onResolved;
  final VoidCallback? onRetry;

  const MerchantOpBanner({
    super.key,
    required this.operationKey,
    required this.statusFn,
    required this.title,
    required this.receiptSummary,
    this.onResolved,
    this.onRetry,
  });

  @override
  State<MerchantOpBanner> createState() => _MerchantOpBannerState();
}

class _MerchantOpBannerState extends State<MerchantOpBanner> {
  Timer? _timer;
  bool _busy = false;
  Map<String, dynamic>? _receipt;
  String? _error;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => _poll());
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_busy || _receipt != null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.statusFn(widget.operationKey);
      if (!mounted) return;
      if (res['found'] == true && res['receipt'] is Map) {
        setState(() => _receipt = Map<String, dynamic>.from(res['receipt'] as Map));
        _timer?.cancel();
        widget.onResolved?.call();
      } else if (res['voided'] == true) {
        setState(() => _receipt = {'voided': true});
        _timer?.cancel();
        widget.onResolved?.call();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _receipt != null;
    final voided = done && _receipt!['voided'] == true;
    final border = voided
        ? A2Z.warnOf(context).withValues(alpha: 0.4)
        : done
            ? A2Z.okOf(context).withValues(alpha: 0.4)
            : A2Z.gold.withValues(alpha: 0.6);
    final icon = voided
        ? Icons.block_rounded
        : done
            ? Icons.check_circle_outline_rounded
            : Icons.hourglass_top_rounded;
    final iconColor = voided
        ? A2Z.warnOf(context)
        : done
            ? A2Z.okOf(context)
            : A2Z.goldDark;
    return ServerCard(
      borderColor: border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      done
                          ? (voided ? 'أُبطلت العملية (المفتاح محجوز)' : 'تم تأكيد العملية')
                          : '${widget.title} — بانتظار التأكيد',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      'مفتاح العملية: ${widget.operationKey}',
                      style: TextStyle(
                          fontSize: 11, color: A2Z.ink3Of(context), fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!done && _error != null) ...[
            const SizedBox(height: 8),
            ServerNotice(message: _error!, error: true),
          ],
          if (done && !voided) ...[
            const SizedBox(height: 8),
            SelectableText(
              widget.receiptSummary(_receipt!),
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context), height: 1.45),
            ),
          ],
          const SizedBox(height: 10),
          if (!done) ...[
            Row(
              children: [
                Expanded(
                  child: ServerSecondaryButton(
                    label: 'تحديث الحالة الآن',
                    icon: Icons.fact_check_outlined,
                    onPressed: _busy ? null : _poll,
                  ),
                ),
                if (widget.onRetry != null) const SizedBox(width: 8),
                if (widget.onRetry != null)
                  Expanded(
                    child: ServerSecondaryButton(
                      label: 'إعادة المحاولة',
                      icon: Icons.replay_rounded,
                      onPressed: _busy ? null : widget.onRetry,
                    ),
                  ),
              ],
            ),
          ] else ...[
            ServerSecondaryButton(
              label: 'إخفاء',
              icon: Icons.close_rounded,
              onPressed: () => widget.onResolved?.call(),
            ),
          ],
        ],
      ),
    );
  }
}

/// لقطة رأس مال استطلاع قصيرة (بدون بانر دائم) — للشاشات التي تكتفي بفحص لمرة واحدة.
Future<Map<String, dynamic>?> pollOperationOnce(
    Future<Map<String, dynamic>> Function(String key) statusFn, String key) async {
  try {
    final res = await statusFn(key);
    return res['found'] == true ? res : null;
  } catch (_) {
    return null;
  }
}
