// ============================================================
// A2Z HORIZON — أجهزتي الموثوقة (v16.9)
// نمط ون كاش: حد 3 أجهزة، جهاز جديد يستلم رمز تفعيل مؤقت (10 دقائق
// كرسالة نظام)، 5 محاولات خاطئة تقفل الجهاز، والإزالة من أي جهاز.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

bool customerDevicesShouldShowEmpty({
  required bool loading,
  required bool failed,
  required int count,
}) => !loading && !failed && count == 0;

class CustomerDevicesPage extends StatefulWidget {
  const CustomerDevicesPage({super.key});

  @override
  State<CustomerDevicesPage> createState() => _CustomerDevicesPageState();
}

class _CustomerDevicesPageState extends State<CustomerDevicesPage> {
  bool _loading = true;
  bool _loadFailed = false;
  List<RegisteredDevice> _devices = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final app = context.read<AppState>();
      final list = await app.wx.deviceList(app.me!.id);
      if (!mounted) return;
      setState(() {
        _devices = list;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            fontFamily: 'A2Z',
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: ok ? A2Z.ok : A2Z.destructive,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _confirmPin(RegisteredDevice dev) async {
    final pinCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        title: Text(
          'تفعيل «${dev.deviceName}»',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            color: A2Z.inkOf(ctx),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'أدخل الرمز المرسل في إشعار النظام (صالح 10 دقائق)',
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'رمز التفعيل',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('لاحقاً'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'تفعيل',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    final pin = pinCtrl.text.trim();
    pinCtrl.dispose();
    if (ok != true) return;
    final app = context.read<AppState>();
    final res = await app.confirmDevicePin(pin);
    _toast(res.message, ok: res.ok);
    await _load();
  }

  Future<void> _remove(RegisteredDevice dev) async {
    // إزالة جهاز إجراء مدمر — تأكيد صريح قبل التنفيذ
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'إزالة الجهاز؟',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        content: Text(
          'سيُزال «${dev.deviceName}» من أجهزتك الموثوقة. إن كان هذا هو جهازك الحالي سيُطلب منك رمز تفعيل عند الدخول القادم.',
          style: const TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.destructiveOf(ctx),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إزالة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final app = context.read<AppState>();
    final res = await app.wx.deviceRemove(userId: app.me!.id, deviceId: dev.id);
    if (!mounted) return;
    _toast(res.message, ok: res.ok);
    await _load();
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'ACTIVE':
        return 'مفعّل';
      case 'PENDING':
        return 'بانتظار الرمز';
      case 'BLOCKED':
        return 'مقفل (محاولات خاطئة)';
      default:
        return s;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.devices_rounded,
                title: 'أجهزتي الموثوقة',
                sub: 'نمط ون كاش — حد 3 أجهزة برمز تفعيل مؤقت',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  // v16.46.3: هيكل قائمة بدل الدوار (حتى ٣ أجهزة)
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 96),
                      child: A2ZSkeletonList(count: 2),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
                          if (_loadFailed)
                            SizedBox(
                              height: 300,
                              child: ErrorRetryCard(
                                label: 'تعذر تحميل الأجهزة الموثوقة',
                                onRetry: _load,
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: A2Z.softBgOf(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: A2Z.lineOf(context)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.shield_outlined, size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'كل جهاز جديد يفتح حسابك يطلب رمزاً مؤقتاً يصلك فوراً. بعد 5 محاولات خاطئة يقفل الجهاز. لا تشارك الرمز مع أحد.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: A2Z.inkSoftOf(context),
                                        height: 1.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (customerDevicesShouldShowEmpty(
                            loading: _loading,
                            failed: _loadFailed,
                            count: _devices.length,
                          ))
                            const EmptyState(
                              icon: Icons.devices_other_rounded,
                              title: 'لا أجهزة مسجلة',
                              sub: 'سيُسجل جهازك تلقائياً بعد الدخول',
                            )
                          else if (!_loadFailed)
                            ..._devices.map(
                              (dev) => Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: dev.status == 'ACTIVE'
                                        ? A2Z
                                              .okOf(context)
                                              .withValues(alpha: 0.45)
                                        : (dev.status == 'BLOCKED'
                                              ? A2Z
                                                    .destructiveOf(context)
                                                    .withValues(alpha: 0.45)
                                              : A2Z
                                                    .warnOf(context)
                                                    .withValues(alpha: 0.45)),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      dev.status == 'ACTIVE'
                                          ? Icons.phone_android_rounded
                                          : (dev.status == 'BLOCKED'
                                                ? Icons.phone_disabled_rounded
                                                : Icons.phone_paused_rounded),
                                      size: 22,
                                      color: dev.status == 'ACTIVE'
                                          ? A2Z.okOf(context)
                                          : (dev.status == 'BLOCKED'
                                                ? A2Z.destructiveOf(context)
                                                : A2Z.warnOf(context)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            dev.deviceName,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13.5,
                                              color: A2Z.inkOf(context),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _statusLabel(dev.status),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: A2Z.ink3Of(context),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (dev.status == 'PENDING')
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                        ),
                                        onPressed: () => _confirmPin(dev),
                                        child: const Text(
                                          'أدخل الرمز',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    IconButton(
                                      tooltip: 'إزالة',
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 20,
                                        color: A2Z.destructiveOf(context),
                                      ),
                                      onPressed: () => _remove(dev),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
