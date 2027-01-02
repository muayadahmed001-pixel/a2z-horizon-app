// ============================================================
// A2Z HORIZON — عناصر مشتركة لشاشات «سجل المزودين» (Registry)
// بوابة جلسة الخادم + تتبع العمليات ثنائية الطور (banner + poll)
// + رقائق الحالة + خرائط التسميات العربية + حقول النماذج الموحدة.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

// ============================================================
// خرائط التسميات العربية لكل رموز الخادم
// ============================================================
String registryKindLabel(String kind) => switch (kind) {
      'WIFI_NETWORK' => 'شبكة واي فاي',
      'DELIVERY_COMPANY' => 'شركة توصيل',
      _ => kind,
    };

String registryWorkspaceStatusLabel(String status) => switch (status) {
      'APPROVED_NOT_CONFIGURED' => 'معتمدة — غير مهيأة',
      'CONFIGURED_INACTIVE' => 'مهيأة — غير مفعّلة',
      'CONFIGURATION_UNVERIFIED' => 'إعداد غير موثّق',
      _ => status,
    };

String registryDraftStateLabel(String state) => switch (state) {
      'NONE' => 'لا مسودة',
      'SAVED' => 'مسودة محفوظة',
      'STALE_REVIEW' => 'مسودة قديمة (مراجعة أحدث)',
      _ => state,
    };

String registryPlanStatusLabel(String status) => switch (status) {
      'DRAFT' => 'مسودة مفعّلة',
      'DISABLED' => 'معطّلة',
      _ => status,
    };

String registryAllowanceLabel(String mode) => switch (mode) {
      'LIMITED' => 'محدود',
      'UNLIMITED' => 'غير محدود',
      'UNKNOWN' => 'غير معروف',
      _ => mode,
    };

String registryBatchStatusLabel(String status) => switch (status) {
      'PREPARED' => 'جاهزة',
      'REVOKED' => 'ملغاة',
      _ => status,
    };

String registryReviewStatusLabel(String status) => switch (status) {
      'PENDING' => 'قيد المراجعة',
      'APPROVED' => 'مقبولة',
      'REJECTED' => 'مرفوضة',
      _ => status,
    };

String registryMembershipStatusLabel(String status) => switch (status) {
      'INVITED' => 'مدعو',
      'ACCEPTED' => 'عضو مقبول',
      'DECLINED' => 'رفض الدعوة',
      'REVOKED' => 'عضوية ملغاة',
      _ => status,
    };

String registryRoleLabel(String role) => switch (role) {
      'MANAGER' => 'مدير',
      'FINANCE_READ' => 'قراءة مالية',
      'DISPATCHER' => 'مرسِل طلبات',
      'DRIVER' => 'كابتن',
      'WIFI_CATALOG' => 'كتالوج الشبكة',
      'WIFI_STOCK' => 'مخزون الشبكة',
      _ => role,
    };

String registryCheckStatusLabel(String status) => switch (status) {
      'PENDING' => 'قيد التحقق',
      'VERIFIED' => 'موثّق',
      _ => status,
    };

/// ترجمة رموز المانعات (blockers) إلى عربية واضحة، مع إظهار الرمز نفسه لغير المعروف
String registryBlockerLabel(String code) => switch (code) {
      'OWNER_KYC_REQUIRED' => 'توثيق هوية مالك الشبكة مطلوب',
      'REGISTRATION_REVIEW_NOT_INDEPENDENT' => 'المراجعة غير مستقلة عن المالك',
      'NO_ENABLED_PLAN' => 'لا توجد باقة مفعّلة',
      'STALE_ENABLED_PLAN' => 'باقة مفعّلة مرتبطة بمراجعة قديمة',
      'POSITIVE_PLAN_PRICE_REQUIRED' => 'سعر موجب مطلوب لكل باقة مفعّلة',
      'KNOWN_PLAN_TERMS_REQUIRED' => 'شروط باقة معروفة مطلوبة',
      'STOCK_METADATA_INCONSISTENT' => 'بيانات المخزون غير متسقة',
      'CURRENT_STOCK_REQUIRED' => 'مخزون حالي مطلوب لكل باقة مفعّلة',
      'ENCRYPTION_KEY_NOT_CONFIGURED' => 'مفتاح حماية البطاقات غير مهيأ على الخادم',
      'ENCRYPTION_KEY_ROTATION_REQUIRED' => 'يتطلب تدوير مفتاح الحماية ترحيل الدفعات أولاً',
      'PLAN_NOT_CURRENT_ENABLED_DRAFT' => 'الباقة ليست مسودة حالية مفعّلة',
      'NO_ENABLED_COVERAGE' => 'لا توجد منطقة تغطية مفعّلة',
      'STALE_COVERAGE' => 'منطقة تغطية مرتبطة بمراجعة قديمة',
      'COVERAGE_COORDINATES_REQUIRED' => 'إحداثيات التغطية مطلوبة',
      'STALE_ROSTER_MEMBERSHIP' => 'عضوية كابتن قديمة أو غير متطابقة',
      'NO_CURRENT_AVAILABLE_DRAFT_DRIVER' => 'لا يوجد كابتن حالي متاح',
      'CURRENT_READINESS_APPROVAL_REQUIRED' => 'اعتماد جاهزية حالي مطلوب',
      'SINGLE_CURRENCY_SETTLEMENT_REQUIRED' => 'عملة تسوية واحدة مطلوبة',
      'MATCHING_MERCHANT_SETTLEMENT_ACCOUNT_REQUIRED' => 'حساب تاجر مطابق للتسوية مطلوب',
      'OWNER_SETTLEMENT_PROPOSAL_REQUIRED' => 'تقديم حساب تسوية المالك مطلوب',
      'SETTLEMENT_PROPOSAL_STALE' => 'حساب التسوية قديم',
      'SEALED_STOCK_VERIFICATION_REQUIRED' => 'يتطلب تحقق الإدارة من المخزون المشفّر',
      'SEALED_STOCK_CHANGED_OR_INVALID' => 'المخزون المشفّر تغيّر أو غير سليم',
      'CURRENT_FULFILLMENT_QUALIFICATION_REQUIRED' => 'تأهيل التجهيز الحالي مطلوب',
      'EXACT_POSITIVE_CURRENT_PLAN_PRICE_REQUIRED' => 'سعر الباقة الحالي غير صالح',
      'CURRENT_PLAN_STOCK_REQUIRED' => 'مخزون الباقة الحالي مطلوب',
      'OUTSTANDING_HOLDS_REQUIRE_RECONCILIATION' => 'حجوزات معلقة تحتاج تسوية',
      'FINANCIAL_SYSTEM_HALTED' => 'النظام المالي متوقف حالياً',
      'SINGLE_USE_STOCK_RESERVATION_AND_CONSUMPTION_NOT_IMPLEMENTED' =>
        'حجز واستهلاك المخزون أحادي الاستخدام غير منفذ',
      'BUYER_BOUND_ENTITLEMENT_AND_AUTHENTICATED_REVEAL_NOT_IMPLEMENTED' =>
        'الاستحقاق المرتبط بالمشتري وكشفه الموثق غير منفذ',
      'ATOMIC_PURCHASE_LEDGER_AND_REFUND_NOT_IMPLEMENTED' => 'القيود الشرائية والاسترداد غير منفذة',
      'EXTERNAL_PROVIDER_TERMS_NOT_SERVER_VERIFIED' => 'شروط المزود غير موثقة من الخادم',
      'BUYER_AUTHORIZATION_REQUIRED_FOR_EXECUTION' => 'تفويض المشتري مطلوب قبل التنفيذ',
      'RESERVATION_SOURCE_RECONCILIATION_REQUIRED' => 'تسوية مصادر الحجز مطلوبة',
      _ => code,
    };

String registryDate(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

// ============================================================
// بوابة جلسة الخادم — كل شاشات السجل تتطلب جلسة خادم فعّالة
// ============================================================
class RegistrySessionGate extends StatelessWidget {
  final Widget child;
  final String screenTitle;
  final IconData icon;

  const RegistrySessionGate({
    super.key,
    required this.child,
    required this.screenTitle,
    this.icon = Icons.cloud_off_outlined,
  });

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().hasServerSession) return child;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: A2Z.warnSoftOf(context),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: A2Z.warnOf(context)),
            ),
            const SizedBox(height: 12),
            Text(
              '«$screenTitle» شاشة خادمية',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: A2Z.inkOf(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'هذه الشاشة تعمل على الخادم المتصل فقط — سجّل الدخول بحساب موثّق ثم افتحها من جديد. لا تُدار مساحات المزودين بالبيانات المحلية.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// تتبّع العمليات ثنائية الطور: POST ينشئ عملية بمفتاح؛ عند نتيجة
// غير مؤكدة (انقطاع/تعارض) نستطيع إجراء الحالة المرافق حتى يظهر
// الإيصال، يدوياً وتلقائياً كل 5 ثوانٍ (يُلغى في dispose).
// ============================================================
mixin RegistryOpsMixin<T extends StatefulWidget> on State<T> {
  final ApiClient api = ApiClient.instance;
  Timer? _opTimer;
  String? opKey;
  String? opLabel;
  String? opStatusPath;
  bool opFound = false;
  bool opChecking = false;
  bool opRunning = false;
  String? opError;
  Map<String, dynamic>? opReceipt;
  Future<Map<String, dynamic>> Function(String key)? _retryCall;

  bool get opPending => opKey != null && !opFound;

  /// رسالة خطأ آخر عملية POST — تُعرض فوق شريط العملية.
  void showError(String message) {
    opError = message;
    if (mounted) setState(() {});
  }

  /// ينفّذ POST خادمياً بمفتاح عملية: يعيد استخدام مفتاح المحاولة غير
  /// المؤكدة تلقائياً، ويعرض الإيصال عند النجاح، ويبدأ تحققاً دورياً عند
  /// انقطاع النتيجة إن وُجد إجراء حالة مرافق (X-operation-status).
  Future<Map<String, dynamic>?> runPost(
    String label,
    Future<Map<String, dynamic>> Function(String key) call, {
    String? statusPath,
  }) async {
    if (opRunning) return null;
    final reuse =
        opKey != null && !opFound && opLabel == label && _retryCall != null;
    final key = reuse ? opKey! : ApiClient.generateIdempotencyKey();
    opRunning = true;
    opError = null;
    if (mounted) setState(() {});
    try {
      final res = await call(key);
      _retryCall = null;
      completeOperation(label, res);
      return res;
    } on ApiException catch (e) {
      final uncertain = e.statusCode == null ||
          (e.statusCode == 409 && e.message.contains('قيد التنفيذ'));
      if (uncertain) {
        _retryCall = call;
        trackUncertainOperation(key: key, label: label, statusPath: statusPath);
      } else {
        _retryCall = null;
        clearOperation();
        showError(e.message);
      }
      return null;
    } catch (_) {
      _retryCall = call;
      trackUncertainOperation(key: key, label: label, statusPath: statusPath);
      return null;
    } finally {
      opRunning = false;
      if (mounted) setState(() {});
    }
  }

  /// إعادة إرسال العملية غير المؤكدة بنفس مفتاحها.
  Future<Map<String, dynamic>?> retryOperation() async {
    if (_retryCall == null || opKey == null || opLabel == null) return null;
    return runPost(opLabel!, _retryCall!, statusPath: opStatusPath);
  }

  /// وصل إيصال مباشرة من POST ناجح — لا حاجة للتحقق الدوري.
  void completeOperation(String label, Map<String, dynamic> receipt) {
    _opTimer?.cancel();
    _opTimer = null;
    opKey = null;
    opStatusPath = null;
    opFound = false;
    opLabel = label;
    opReceipt = receipt;
    if (mounted) setState(() {});
  }

  /// نتيجة العملية غير مؤكدة (انقطاع/مفتاح قيد التنفيذ) — ابدأ التحقق الدوري.
  void trackUncertainOperation({
    required String key,
    required String label,
    String? statusPath,
  }) {
    opKey = key;
    opLabel = label;
    opStatusPath = statusPath;
    opFound = false;
    opReceipt = null;
    _opTimer?.cancel();
    _opTimer = null;
    if (statusPath != null) {
      _opTimer =
          Timer.periodic(const Duration(seconds: 5), (_) => refreshOperation());
    }
    if (mounted) setState(() {});
    if (statusPath != null) refreshOperation();
  }

  Future<void> refreshOperation() async {
    if (opStatusPath == null || opKey == null || opFound || opChecking) return;
    if (mounted) setState(() => opChecking = true);
    try {
      final res = await api.get(opStatusPath!, queryParameters: {'key': opKey});
      if (!mounted) return;
      if (res['found'] == true) {
        opFound = true;
        opReceipt = serverMap(res['receipt']);
        _opTimer?.cancel();
        _opTimer = null;
        setState(() {});
      } else {
        setState(() {});
      }
    } catch (_) {
      // أخطاء التحقق المؤقتة تُتجاهل — يعيد المؤقت المحاولة تلقائياً.
    } finally {
      if (mounted) setState(() => opChecking = false);
    }
  }

  void clearOperation() {
    _opTimer?.cancel();
    _opTimer = null;
    opKey = null;
    opLabel = null;
    opStatusPath = null;
    opFound = false;
    opReceipt = null;
    _retryCall = null;
    if (mounted) setState(() {});
  }

  /// يُستدعى من dispose() في كل شاشة تستخدم هذا المزيج.
  void disposeOperations() {
    _opTimer?.cancel();
    _opTimer = null;
  }

  /// شريط حالة العملية المعلّقة/الواصل + خطأ آخر عملية — يُبنى داخل الواجهة.
  Widget? buildOperationBanner() {
    if (opKey == null && opReceipt == null && opError == null) return null;
    return Column(children: [
      if (opError != null)
        ServerNotice(message: opError!),
      if (opKey != null || opReceipt != null)
        RegistryOpBanner(
          label: opLabel ?? 'عملية قيد التنفيذ',
          keyId: opKey,
          found: opFound,
          checking: opChecking,
          receipt: opReceipt,
          onRefresh: refreshOperation,
          onRetry: _retryCall != null ? retryOperation : null,
          onClose: clearOperation,
        ),
    ]);
  }
}

/// شريط العملية: أصفر أثناء انعدام اليقين، أخضر عند وصول الإيصال.
class RegistryOpBanner extends StatelessWidget {
  final String label;
  final String? keyId;
  final bool found;
  final bool checking;
  final Map<String, dynamic>? receipt;
  final VoidCallback? onRefresh;
  final VoidCallback? onRetry;
  final VoidCallback? onClose;

  const RegistryOpBanner({
    super.key,
    required this.label,
    this.keyId,
    required this.found,
    required this.checking,
    this.receipt,
    this.onRefresh,
    this.onRetry,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    // إيصال وصل مباشرة (استجابة 200) أو ظهر عبر نقطة الحالة = مؤكد.
    final ok = found || receipt != null;
    final fg = ok ? A2Z.okOf(context) : A2Z.warnOf(context);
    final soft = ok ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context);
    final operation = serverText(receipt ?? const {}, 'operation');
    final requestHash = serverText(receipt ?? const {}, 'requestHash');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(A2ZRadius.lg),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.check_circle_outline : Icons.hourglass_top_rounded,
                size: 20,
                color: fg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ok ? 'وصل إيصال العملية: $label' : 'نتيجة العملية غير مؤكدة: $label',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                    color: fg,
                  ),
                ),
              ),
              if (checking)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              if (!ok)
                IconButton(
                  tooltip: 'تحقق الآن',
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              IconButton(
                tooltip: 'إغلاق',
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          if (!ok && onRetry != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ServerSecondaryButton(
                label: 'إعادة إرسال نفس الطلب بنفس المفتاح',
                icon: Icons.replay_rounded,
                onPressed: onRetry,
              ),
            ),
          if (keyId != null && !ok) ...[
            const SizedBox(height: 4),
            Text(
              'مفتاح العملية:',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
            ),
            SelectableText(
              keyId!,
              style: TextStyle(
                fontSize: 11.5,
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w700,
                color: A2Z.inkOf(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                onRefresh != null
                    ? 'يتم التحقق تلقائياً كل 5 ثوانٍ حتى يظهر إيصال العملية من الخادم.'
                    : 'لا يوجد إجراء حالة مرافق لهذه العملية — أعد الإرسال بنفس المفتاح حتى يصل الإيصال.',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
              ),
            ),
          ],
          if (ok && operation.isNotEmpty)
            Text('العملية: $operation',
                style: TextStyle(fontSize: 11.5, color: A2Z.inkOf(context))),
          if (ok && requestHash.isNotEmpty)
            Text(
              'بصمة الطلب: ${requestHash.length > 18 ? '${requestHash.substring(0, 18)}…' : requestHash}',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// رقائق الحالة والاختيارات والحقول
// ============================================================
class RegistryChip extends StatelessWidget {
  final String label;
  final Color color;
  final Color soft;

  const RegistryChip({
    super.key,
    required this.label,
    required this.color,
    required this.soft,
  });

  static RegistryChip ok(BuildContext context, String label) => RegistryChip(
        label: label,
        color: A2Z.okOf(context),
        soft: A2Z.okSoftOf(context),
      );

  static RegistryChip warn(BuildContext context, String label) => RegistryChip(
        label: label,
        color: A2Z.warnOf(context),
        soft: A2Z.warnSoftOf(context),
      );

  static RegistryChip off(BuildContext context, String label) => RegistryChip(
        label: label,
        color: A2Z.ink3Of(context),
        soft: A2Z.softBgOf(context),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(A2ZRadius.full),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

Widget registrySelect(
  BuildContext context,
  String label,
  String? value,
  Map<String, String> choices,
  ValueChanged<String?>? change,
  IconData icon,
) {
  return DropdownButtonFormField<String>(
    key: ValueKey('$label-$value'),
    initialValue: choices.containsKey(value) ? value : null,
    isExpanded: true,
    borderRadius: BorderRadius.circular(14),
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: A2Z.softBgOf(context),
    ),
    items: choices.entries
        .map((e) => DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ))
        .toList(),
    onChanged: change,
  );
}

TextField registryField(
  BuildContext context,
  TextEditingController controller, {
  required String label,
  required IconData icon,
  String? hint,
  TextInputType? keyboard,
  bool digits = false,
  bool ltr = false,
  bool enabled = true,
  int maxLines = 1,
}) {
  return TextField(
    controller: controller,
    enabled: enabled,
    keyboardType: keyboard,
    maxLines: maxLines,
    textDirection: ltr ? TextDirection.ltr : null,
    style: TextStyle(fontSize: 13.5, color: A2Z.inkOf(context)),
    inputFormatters: digits ? [FilteringTextInputFormatter.digitsOnly] : null,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: A2Z.softBgOf(context),
    ),
  );
}

Future<bool> registryConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'تأكيد',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      content: Text(message, style: const TextStyle(fontSize: 13, height: 1.5)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel, style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    ),
  );
  return ok == true;
}

Widget registryLoading([String label = 'جارٍ تحميل البيانات من الخادم…']) => Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(height: 14),
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );

Widget registryErrorView(BuildContext context, String message, VoidCallback? onRetry) => Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 40, color: A2Z.destructiveOf(context)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.5),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              ServerSecondaryButton(label: 'إعادة المحاولة', icon: Icons.refresh_rounded, onPressed: onRetry),
            ],
          ],
        ),
      ),
    );

/// شاشة خطأ كاملة (تُستخدم داخل جسم ServerPage).
Widget registryFatalView(BuildContext context, String message, VoidCallback onRetry) => Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 40, color: A2Z.destructiveOf(context)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.5),
            ),
            const SizedBox(height: 12),
            ServerSecondaryButton(label: 'إعادة التحميل', icon: Icons.refresh_rounded, onPressed: onRetry),
          ],
        ),
      ),
    );
