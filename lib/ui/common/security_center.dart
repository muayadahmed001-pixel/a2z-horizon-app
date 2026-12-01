// ============================================================
// A2Z HORIZON — مركز الأمان والحساب (كل الأدوار)
// REQ العميل: «زر الأمان ورمز الدفع يفتح تغيير كلمة المرور فقط —
// الإعدادات ناقصة». هذا المركز يكمل الناقص في مكان واحد وواضح:
//   1) رمز الدفع السري: الحالة + تعيين/تغيير/إزالة (PayPin كامل)
//   2) تغيير كلمة المرور (نموذج كامل بألوان الثيم لا ثوابت فاتحة)
//   3) توثيق الهوية KYC بحالة حية (موثق/قيد المراجعة/غير موثق)
//   4) الجلسة والخروج الآمن
//   5) نصائح الأمان
// تُستخدم من إعدادات العميل ومن «الحساب والأمان» في كل البوابات الأخرى
// (التاجر/نقطة البيع/الكابتن/الوكيل/الإدارة) عبر A2ZCommonSettings.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_lock.dart';
import '../../core/pay_pin.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../customer/customer_account_view.dart' show CustomerKycScreen;
import '../customer/customer_account_widgets.dart' show A2ZBanner;
import 'settings.dart';
import 'widgets.dart';

class A2ZSecurityCenter extends StatefulWidget {
  const A2ZSecurityCenter({super.key});

  @override
  State<A2ZSecurityCenter> createState() => _A2ZSecurityCenterState();
}

class _A2ZSecurityCenterState extends State<A2ZSecurityCenter> {
  bool _pinOn = false;
  bool _pinLoading = true;
  bool _showPasswordForm = false;

  // v16.4.7: الدخول بالبصمة — حالة التبديل ودعم الجهاز
  bool _bioOn = false;
  bool _bioSupported = false;
  bool _bioLoading = true;

  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _pwLoading = false;
  String _pwError = '';
  bool _pwDone = false;

  @override
  void initState() {
    super.initState();
    _refreshPin();
    _refreshBiometric();
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshPin() async {
    try {
      final on = await PayPin.enabled;
      if (!mounted) return;
      setState(() {
        _pinOn = on;
        _pinLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _pinLoading = false);
    }
  }

  Future<void> _refreshBiometric() async {
    try {
      final supported = await AppLock.deviceSupportsBiometrics;
      final on = await AppLock.isBiometricEnabled;
      if (!mounted) return;
      setState(() {
        _bioSupported = supported;
        _bioOn = on;
        _bioLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _bioLoading = false);
    }
  }

  /// تفعيل/إيقاف الدخول بالبصمة — عند التفعيل نطلب تحققاً بالبصمة أولاً
  /// للتأكد أن صاحب الجهاز هو من يفعّلها (وليس شخصاً يعبث بالهاتف المفتوح)
  Future<void> _toggleBiometric(bool v) async {
    if (v) {
      final verified = await AppLock.unlock();
      if (!verified) {
        if (mounted) toast(context, 'لم يتم التحقق بالبصمة — لم تُفعّل الحماية', error: true);
        _refreshBiometric();
        return;
      }
      await AppLock.setBiometricEnabled(true);
      if (mounted) {
        context.read<AppState>().unlockSession(); // الجلسة الحالية مفتوحة — لا قفل فوري
        toast(context, 'تم تفعيل الدخول بالبصمة ✓ ستحمي التطبيق عند كل إقلاع');
      }
    } else {
      await AppLock.setBiometricEnabled(false);
      if (mounted) toast(context, 'أُوقف الدخول بالبصمة');
    }
    _refreshBiometric();
  }

  Future<void> _managePin() async {
    final ok = await PayPin.showSetPinSheet(
      context,
      intro: _pinOn ? 'أدخل رمزك الحالي ثم اختر الجديد — أو أزل الحماية' : 'اختر رمزاً يسهل تذكره ويصعب تخمينه',
    );
    if (ok) {
      if (!mounted) return;
      toast(context, _pinOn ? 'تم تحديث رمز الدفع ✓' : 'تم تفعيل رمز الدفع ✓');
    }
    _refreshPin();
  }

  Future<void> _submitPassword() async {
    final current = _currentCtrl.text;
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;

    if (current.isEmpty) {
      setState(() => _pwError = 'أدخل كلمة المرور الحالية');
      return;
    }
    if (next.length < 8) {
      setState(() => _pwError = 'كلمة المرور الجديدة يجب أن تكون 8 أحرف على الأقل');
      return;
    }
    if (next != confirm) {
      setState(() => _pwError = 'الكلمة الجديدة وتأكيدها غير متطابقين');
      return;
    }

    final app = context.read<AppState>();
    setState(() {
      _pwLoading = true;
      _pwError = '';
    });

    OpResult res;
    try {
      res = await app.changePassword(currentPassword: current, newPassword: next);
    } catch (_) {
      res = OpResult(false, 'تعذر تغيير كلمة المرور الآن — حاول مرة أخرى');
    }

    if (!mounted) return;
    setState(() {
      _pwLoading = false;
      if (res.ok) {
        _pwDone = true;
        _showPasswordForm = false;
        _currentCtrl.clear();
        _newCtrl.clear();
        _confirmCtrl.clear();
      } else {
        _pwError = res.message;
      }
    });
    if (res.ok && mounted) toast(context, 'غُيّرت كلمة المرور بنجاح ✓');
  }

  Future<void> _logout() async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'تسجيل الخروج',
      message: 'هل تريد تسجيل الخروج من حسابك؟',
      subMessage: 'ستبقى بيانات هذا الجهاز محفوظة ويمكنك الدخول مجدداً في أي وقت.',
      confirmLabel: 'تسجيل الخروج',
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (ok && context.mounted) await context.read<AppState>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final kycVerified = me.isVerified;
    final kycPending = me.kyc == 'SUBMITTED';

    return Scaffold(
      backgroundColor: A2Z.bgOf(context),
      appBar: A2ZAppBar(title: 'الأمان والحساب'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // ---------- ترويسة الحساب ----------
          A2ZProfileHeader(
            name: me.shownName,
            phone: me.phone,
            roleLabel: a2zRoleLabel(me.role),
            avatar: '🔐',
            kyc: me.kyc,
            onTap: null,
          ),

          // ---------- رمز الدفع السري ----------
          A2ZSettingsGroup(
            icon: Icons.pin_rounded,
            title: 'رمز الدفع السري',
            subtitle: '6 أرقام تُطلب قبل كل عملية دفع أو تحويل لحماية أموالك',
            tiles: [
              A2ZSettingsTile(
                icon: _pinOn ? Icons.lock_rounded : Icons.lock_open_rounded,
                tint: _pinOn ? null : Theme.of(context).colorScheme.primary,
                title: _pinOn ? 'الحماية مفعّلة' : 'الحماية غير مفعّلة',
                subtitle: _pinOn
                    ? 'يُطلب رمزك قبل الدفع والتحويل — اضغط لتغييره أو إزالته'
                    : 'فعّله الآن — بلا رمز أي من يفتح الجهاز يمكنه صرف محفظتك',
                badge: _pinLoading ? null : (_pinOn ? 'مفعّل' : 'متوقف'),
                onTap: _pinLoading ? null : _managePin,
              ),
              A2ZSettingsTile(
                icon: Icons.pin_drop_rounded,
                title: 'تغيير الرمز أو إزالته',
                subtitle: 'تحقق من الرمز الحالي ثم اختر رمزاً جديداً أو أوقف الحماية',
                onTap: _pinLoading ? null : _managePin,
              ),
            ],
          ),

          // ---------- كلمة المرور ----------
          A2ZSettingsGroup(
            icon: Icons.password_rounded,
            title: 'كلمة المرور',
            subtitle: '8 أحرف على الأقل — ولا تُعِد استخدام كلمة قديمة',
            tiles: [
              A2ZSettingsTile(
                icon: Icons.key_rounded,
                title: _showPasswordForm ? 'إغلاق نموذج التغيير' : 'تغيير كلمة المرور',
                subtitle: 'الكلمة الحالية ثم الجديدة وتأكيدها — تُحدَّث على الخادم فوراً',
                toggleValue: _showPasswordForm,
                onToggle: (_) => setState(() {
                  _showPasswordForm = !_showPasswordForm;
                  _pwError = '';
                  _pwDone = false;
                }),
              ),
            ],
          ),

          // نموذج تغيير كلمة المرور (يظهر عند التفعيل)
          if (_showPasswordForm) ...[
            _PasswordFormCard(
              currentCtrl: _currentCtrl,
              newCtrl: _newCtrl,
              confirmCtrl: _confirmCtrl,
              obscureCurrent: _obscureCurrent,
              obscureNew: _obscureNew,
              obscureConfirm: _obscureConfirm,
              loading: _pwLoading,
              error: _pwError,
              canSubmit: _currentCtrl.text.isNotEmpty && _newCtrl.text.length >= 8 && _confirmCtrl.text.isNotEmpty,
              onToggleObscureCurrent: () => setState(() => _obscureCurrent = !_obscureCurrent),
              onToggleObscureNew: () => setState(() => _obscureNew = !_obscureNew),
              onToggleObscureConfirm: () => setState(() => _obscureConfirm = !_obscureConfirm),
              onChanged: () => setState(() => _pwError = ''),
              onSubmit: _submitPassword,
            ),
            const SizedBox(height: 18),
          ],

          if (_pwDone) ...[
            A2ZBanner(
              icon: '✅',
              title: 'غُيّرت كلمة المرور',
              text: 'تم تحديث كلمة المرور لحسابك بنجاح — استخدم الكلمة الجديدة في الدخول القادم.',
              tone: 'ok',
            ),
            const SizedBox(height: 18),
          ],

          // ---------- توثيق الهوية ----------
          A2ZSettingsGroup(
            icon: Icons.verified_user_rounded,
            title: 'توثيق الهوية',
            subtitle: 'بطاقة/جواز/رخصة + سيلفي لرفع حدود حسابك',
            tiles: [
              A2ZSettingsTile(
                icon: kycVerified ? Icons.verified_rounded : Icons.fact_check_rounded,
                tint: kycVerified ? A2Z.okOf(context) : (kycPending ? A2Z.warnOf(context) : null),
                title: kycVerified ? 'حسابك موثق' : (kycPending ? 'توثيقك قيد المراجعة' : 'حسابك غير موثق'),
                subtitle: kycVerified
                    ? 'الحدود الكاملة مفعّلة — يمكنك مراجعة مستندك أو إعادة التقديم'
                    : (kycPending ? 'سيصلك إشعار فور اعتماد الإدارة مستندك' : 'رفع الحدود والتسويات تتطلب توثيقاً — ابدأ الآن'),
                badge: kycVerified ? 'موثق' : (kycPending ? 'مراجعة' : 'مطلوب'),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomerKycScreen(
                        me: me,
                        onKycSubmitted: () async {
                          await app.refresh();
                        },
                      ),
                    ),
                  );
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),

          // ---------- الجلسة ----------
          A2ZSettingsGroup(
            icon: Icons.phonelink_lock_rounded,
            title: 'الجلسة والأجهزة',
            subtitle: 'أمان الدخول على هذا الجهاز',
            tiles: [
              // v16.4.7: الدخول بالبصمة — REQ العميل «اين تفعيل تسجيل الدخول بالبصمه»
              A2ZSettingsTile(
                icon: Icons.fingerprint_rounded,
                title: 'الدخول بالبصمة',
                subtitle: _bioLoading
                    ? 'جارٍ فحص مستشعر البصمة…'
                    : _bioSupported
                        ? 'عند فتح التطبيق تُطلب بصمتك (أو بصمة الوجه) قبل الوصول لحسابك — بدل البقاء مفتوحاً لأي يفتح الجهاز'
                        : 'لا يوجد مستشعر بصمة/وجه على هذا الجهاز — الخيار متاح على الأجهزة الداعمة فقط',
                toggleValue: _bioLoading ? false : (_bioSupported && _bioOn),
                onToggle: (_bioLoading || !_bioSupported) ? null : _toggleBiometric,
              ),
              const A2ZSettingsTile(
                icon: Icons.smartphone_rounded,
                title: 'هذا الجهاز',
                subtitle: 'جلستك الحالية نشطة — بيانات الجهاز مشفرة محلياً ورمز الدفع لا يُرسل للخادم أبداً',
              ),
              A2ZSettingsTile(
                icon: Icons.logout_rounded,
                title: 'تسجيل الخروج',
                subtitle: 'إنهاء الجلسة مع بقاء بيانات الجهاز للدخول لاحقاً',
                danger: true,
                onTap: _logout,
              ),
            ],
          ),

          // ---------- نصائح ----------
          const A2ZBanner(
            icon: '🛡️',
            title: 'نصائح الأمان',
            text: 'لا تشارك رمز التحقق أو رمز الدفع مع أحد • موظفو A2Z لا يطلبون كلمة مرورك أبداً • تصلك إشعارات عند أي تغيير أمني.',
            tone: 'info',
          ),
          const SizedBox(height: 10),
          const A2ZVersionFooter(),
        ],
      ),
    );
  }
}

/// بطاقة نموذج تغيير كلمة المرور — نفس بنية CustomerSecurityView لكن
/// بألوان الثيم المتكيفة (لا ثوابت فاتحة تنكسر في الوضع الليلي)
class _PasswordFormCard extends StatelessWidget {
  final TextEditingController currentCtrl;
  final TextEditingController newCtrl;
  final TextEditingController confirmCtrl;
  final bool obscureCurrent;
  final bool obscureNew;
  final bool obscureConfirm;
  final bool loading;
  final String error;
  final bool canSubmit;
  final VoidCallback onToggleObscureCurrent;
  final VoidCallback onToggleObscureNew;
  final VoidCallback onToggleObscureConfirm;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;

  const _PasswordFormCard({
    required this.currentCtrl,
    required this.newCtrl,
    required this.confirmCtrl,
    required this.obscureCurrent,
    required this.obscureNew,
    required this.obscureConfirm,
    required this.loading,
    required this.error,
    required this.canSubmit,
    required this.onToggleObscureCurrent,
    required this.onToggleObscureNew,
    required this.onToggleObscureConfirm,
    required this.onChanged,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(context, label: 'كلمة المرور الحالية', controller: currentCtrl, obscure: obscureCurrent, onToggle: onToggleObscureCurrent),
          const SizedBox(height: 12),
          _field(context, label: 'كلمة المرور الجديدة', controller: newCtrl, obscure: obscureNew, onToggle: onToggleObscureNew),
          const SizedBox(height: 12),
          _field(context, label: 'تأكيد الكلمة الجديدة', controller: confirmCtrl, obscure: obscureConfirm, onToggle: onToggleObscureConfirm),
          if (error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: A2Z.badSoftOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 16, color: A2Z.destructiveOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.destructiveOf(context), fontFamily: 'A2Z'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (loading || !canSubmit) ? null : onSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: cs.primary,
                disabledBackgroundColor: cs.primary.withValues(alpha: 0.45),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Text('تغيير كلمة المرور', style: TextStyle(fontFamily: 'A2Z', fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context), fontFamily: 'A2Z'),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: TextField(
            controller: controller,
            obscureText: obscure,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: A2Z.inkOf(context), fontFamily: 'A2Z'),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: InputBorder.none,
              suffixIcon: IconButton(
                tooltip: obscure ? 'إظهار' : 'إخفاء',
                icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 19, color: A2Z.ink3Of(context)),
                onPressed: onToggle,
              ),
            ),
            onChanged: (_) => onChanged(),
          ),
        ),
      ],
    );
  }
}
