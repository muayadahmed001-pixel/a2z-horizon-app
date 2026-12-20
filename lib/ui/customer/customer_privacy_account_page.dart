// ============================================================
// A2Z HORIZON — الخصوصية والحساب (v16.9)
// 1) الرقم البديل (Alias) — نمط كاش ONE: تحويل إليك بلا كشف رقمك
// 2) حذف الحساب بأسباب — نمط كاش ONE: بشرط صفر الرصيد + كتالوج
//    أسباب + تأكيد كتابي، وطلب يُراجع من الإدارة خلال 24 ساعة.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

bool customerPrivacyShouldShowRetry({
  required bool loading,
  required bool failed,
}) => !loading && failed;

class CustomerPrivacyAccountPage extends StatefulWidget {
  const CustomerPrivacyAccountPage({super.key});

  @override
  State<CustomerPrivacyAccountPage> createState() =>
      _CustomerPrivacyAccountPageState();
}

class _CustomerPrivacyAccountPageState
    extends State<CustomerPrivacyAccountPage> {
  bool _loading = true;
  bool _loadFailed = false;
  String? _alias;
  bool _aliasEnabled = false;
  DeletionRequest? _deletionReq;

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
      final me = await app.repo.user(app.me!.id);
      final del = await app.wx.latestDeletionRequest(app.me!.id);
      if (!mounted) return;
      setState(() {
        _alias = me.alias;
        _aliasEnabled = me.aliasEnabled;
        _deletionReq = del;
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

  /// توست موحّد مع هوية التطبيق (كان SnackBar محلياً بلونين ثابتين)
  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    toast(context, msg, error: !ok);
  }

  Future<void> _toggleAlias(bool enable) async {
    final app = context.read<AppState>();
    final res = enable
        ? await app.wx.aliasEnable(userId: app.me!.id)
        : await app.wx.aliasDisable(userId: app.me!.id);
    _toast(res.message, ok: res.ok);
    await _load();
  }

  // ==================== حذف الحساب ====================

  Future<void> _startDeletion() async {
    final selected = <String>{};
    final otherCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    // الخطأ يظهر داخل الورقة — كان SnackBar يظهر خلف الورقة فلا يراه المستخدم
    final confirmErr = ValueNotifier<String?>(null);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.88,
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: A2Z.destructiveOf(ctx),
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'حذف الحساب نهائياً',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: A2Z.destructiveOf(ctx),
                          ),
                        ),
                      ),
                      // إغلاق واضح للورقة — كانت تُغلق بال scrim فقط
                      IconButton(
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'لا رجعة بعد الحذف: سجلاتك وقيودك المالية تُحفظ للمحاسبة، لكن حسابك وأرصدتك تُغلق. يجب أن يكون رصيدك صفراً.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: A2Z.ink3Of(ctx),
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'لماذا تحذف حسابك؟ (يساعدنا لنتحسن)',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: A2Z.inkOf(ctx),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // أسباب الحذف كرقائق مضغوطة (طلب العميل: قوائم اختيار طويلة → عنصر مضمّن)
                  // — كانت 8 CheckboxListTile تستهلك ~400dp من ارتفاع الورقة
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final r in DeletionReasons.all)
                        FilterChip(
                          label: Text(
                            DeletionReasons.labelOf(r.$1),
                            style: TextStyle(
                              fontSize: 12,
                              color: A2Z.inkOf(ctx),
                            ),
                          ),
                          selected: selected.contains(r.$1),
                          selectedColor: A2Z
                              .destructiveOf(ctx)
                              .withValues(alpha: 0.14),
                          checkmarkColor: A2Z.destructiveOf(ctx),
                          backgroundColor: A2Z.softBgOf(ctx),
                          side: BorderSide(
                            color: selected.contains(r.$1)
                                ? A2Z.destructiveOf(ctx).withValues(alpha: 0.6)
                                : A2Z.lineOf(ctx),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onSelected: (v) => setSheet(
                            () =>
                                v ? selected.add(r.$1) : selected.remove(r.$1),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: otherCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'اشرح أكثر (اختياري)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmCtrl,
                    onChanged: (_) {
                      if (confirmErr.value != null) confirmErr.value = null;
                    },
                    decoration: InputDecoration(
                      labelText: 'اكتب «حذف» للتأكيد',
                      border: const OutlineInputBorder(),
                      errorMaxLines: 2,
                    ),
                  ),
                  ValueListenableBuilder<String?>(
                    valueListenable: confirmErr,
                    builder: (_, err, __) => err == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  size: 16,
                                  color: A2Z.destructiveOf(ctx),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    err,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: A2Z.destructiveOf(ctx),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: A2Z.destructive,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () {
                        if (confirmCtrl.text.trim() != 'حذف') {
                          // الخطأ داخل الورقة — كان SnackBar خلف الورقة غير مرئي
                          confirmErr.value = 'اكتب «حذف» بالضبط للتأكيد';
                          return;
                        }
                        Navigator.pop(ctx, true);
                      },
                      child: const Text(
                        'طلب الحذف النهائي',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final otherReason = otherCtrl.text;
    otherCtrl.dispose();
    confirmCtrl.dispose();
    confirmErr.dispose();
    if (ok != true) return;
    final app = context.read<AppState>();
    final res = await app.wx.requestAccountDeletion(
      userId: app.me!.id,
      reasons: selected.toList(),
      otherReason: otherReason,
    );
    _toast(res.message, ok: res.ok);
    await _load();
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
                icon: Icons.privacy_tip_rounded,
                title: 'الخصوصية والحساب',
                sub: 'الرقم البديل + حذف الحساب بأسباب',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingView()
                  : customerPrivacyShouldShowRetry(
                      loading: _loading,
                      failed: _loadFailed,
                    )
                  ? ErrorRetryCard(
                      label: 'تعذر تحميل إعدادات الخصوصية',
                      onRetry: _load,
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
                        // ---------- الرقم البديل ----------
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: A2Z.lineOf(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: A2Z
                                          .infoOf(context)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.shuffle_rounded,
                                      size: 18,
                                      color: A2Z.infoOf(context),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'الرقم البديل (Alias)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: A2Z.inkOf(context),
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: _aliasEnabled,
                                    onChanged: _toggleAlias,
                                  ),
                                ],
                              ),
                              Text(
                                _aliasEnabled
                                    ? 'عطّل الرقم البديل إن لم تعد تريد التحويل إليك به'
                                    : 'فعّل الرقم البديل ليستطيع الناس تحويلك بلا كشف رقم هاتفك — نمط كاش ONE',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: A2Z.ink3Of(context),
                                ),
                              ),
                              if (_aliasEnabled && _alias != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: A2Z.softBgOf(context),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        _alias!,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 2,
                                          color: cs.primary,
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: 'نسخ',
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          Clipboard.setData(
                                            ClipboardData(text: _alias!),
                                          );
                                          _toast('نُسخ الرقم البديل');
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // ---------- طلب الحذف السابق ----------
                        if (_deletionReq != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: A2Z.warnSoftOf(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: A2Z
                                    .warnOf(context)
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.pending_actions_rounded,
                                  color: A2Z.warnOf(context),
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'لديك طلب حذف قيد المراجعة (${Dates.fmtDate(_deletionReq!.createdAt)}) — الأسباب: ${_deletionReq!.reasonList.map(DeletionReasons.labelOf).join('، ')}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: A2Z.inkOf(context),
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // ---------- حذف الحساب ----------
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: A2Z
                                  .destructiveOf(context)
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.delete_forever_rounded,
                                    size: 20,
                                    color: A2Z.destructiveOf(context),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'حذف الحساب نهائياً',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: A2Z.destructiveOf(context),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'بشرط صفر الرصيد (نمط كاش ONE): اسحب أو حوّل كل رصيدك وبِع معادنك وأغلق ضماناتك أولاً. طلبك يُراجع خلال 24 ساعة.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: A2Z.ink3Of(context),
                                  height: 1.6,
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: A2Z.destructiveOf(context),
                                    side: BorderSide(
                                      color: A2Z
                                          .destructiveOf(context)
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                  onPressed: _startDeletion,
                                  child: const Text(
                                    'طلب حذف الحساب',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
