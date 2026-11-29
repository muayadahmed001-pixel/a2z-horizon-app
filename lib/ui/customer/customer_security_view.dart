// ============================================================
// A2Z HORIZON — مركز الأمان وكلمة المرور وجلسة الخروج (مطابقة Next.js 1:1)
// client-account.tsx: SecuritySheet + LogoutSheet
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../auth/login_screen.dart';
import 'customer_account_widgets.dart';

/// شاشة الأمان وكلمة المرور (مطابقة لـ SecuritySheet)
class CustomerSecurityView extends StatefulWidget {
  const CustomerSecurityView({super.key});

  @override
  State<CustomerSecurityView> createState() => _CustomerSecurityViewState();
}

class _CustomerSecurityViewState extends State<CustomerSecurityView> {
  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  bool _loading = false;
  String _error = '';
  bool _done = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final current = _currentCtrl.text;
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;

    if (next != confirm) {
      setState(() => _error = 'الكلمة الجديدة وتأكيدها غير متطابقين');
      return;
    }

    if (next.length < 8) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 8 أحرف على الأقل');
      return;
    }

    if (current.isEmpty) {
      setState(() => _error = 'أدخل كلمة المرور الحالية');
      return;
    }

    final app = context.read<AppState>();

    setState(() {
      _loading = true;
      _error = '';
    });

    // الخادم أولاً (يفرض 8 أحرف) ثم المحرك المحلي عند انقطاع الاتصال فقط
    OpResult res;
    try {
      res = await app.changePassword(currentPassword: current, newPassword: next);
    } catch (_) {
      res = OpResult(false, 'تعذر تغيير كلمة المرور الآن — حاول مرة أخرى');
    }

    if (!mounted) return;

    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = res.message;
      });
      return;
    }

    setState(() {
      _loading = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return A2ZMiniScreen(
      title: 'الأمان وكلمة المرور',
      icon: '🔐',
      child: _done ? _buildSuccessView() : _buildFormView(),
    );
  }

  Widget _buildSuccessView() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            children: [
              const A2ZSuccessReceipt(
                title: 'غُيّرت كلمة المرور',
                subtitle: 'تم تحديث كلمة المرور لحسابك بنجاح. استخدم الكلمة الجديدة في تسجيل الدخول القادم.',
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('تم', style: TextStyle(fontFamily: 'A2Z', fontSize: 14.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFormView() {
    final canSubmit = _currentCtrl.text.isNotEmpty &&
        _newCtrl.text.length >= 8 &&
        _confirmCtrl.text.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // بطاقة تغيير كلمة المرور
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ترويسة القسم
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Text('🔑', style: TextStyle(fontSize: 18)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تغيير كلمة المرور',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          '8 أحرف على الأقل — ولا تُعِد استخدام كلمة قديمة',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // كلمة المرور الحالية
              _buildPasswordField(
                label: 'كلمة المرور الحالية',
                controller: _currentCtrl,
                obscure: _obscureCurrent,
                onToggleObscure: () => setState(() => _obscureCurrent = !_obscureCurrent),
              ),
              const SizedBox(height: 14),

              // كلمة المرور الجديدة
              _buildPasswordField(
                label: 'كلمة المرور الجديدة',
                controller: _newCtrl,
                obscure: _obscureNew,
                onToggleObscure: () => setState(() => _obscureNew = !_obscureNew),
              ),
              const SizedBox(height: 14),

              // تأكيد الكلمة الجديدة
              _buildPasswordField(
                label: 'تأكيد الكلمة الجديدة',
                controller: _confirmCtrl,
                obscure: _obscureConfirm,
                onToggleObscure: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              const SizedBox(height: 16),

              // سطر الخطأ إن وجد
              if (_error.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    children: [
                      const Text('⚠️', style: TextStyle(fontSize: 16)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error,
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // زر التغيير
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_loading || !canSubmit) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primary,
                    disabledBackgroundColor: A2Z.primary.withValues(alpha: 0.45),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Text(
                          'تغيير كلمة المرور',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // بطاقة نصائح الأمان
        const A2ZBanner(
          icon: '🛡️',
          title: 'نصائح الأمان',
          text: 'لا تشارك رمز التحقق مع أحد • موظفو A2Z لا يطلبون كلمة مرورك أبداً • ستصلك إشعار عند أي تغيير.',
          tone: 'info',
        ),
      ],
    );
  }

  Widget _buildPasswordField({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggleObscure,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'A2Z',
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF475569),
          ),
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
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: A2Z.inkOf(context),
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: InputBorder.none,
              suffixIcon: IconButton(
                tooltip: obscure ? 'إظهار الكلمة' : 'إخفاء الكلمة',
                icon: Icon(
                  obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 19,
                  color: const Color(0xFF94A3B8),
                ),
                onPressed: onToggleObscure,
              ),
            ),
            onChanged: (_) => setState(() => _error = ''),
          ),
        ),
      ],
    );
  }
}

/// نافذة تأكيد تسجيل الخروج (مطابقة لـ LogoutSheet في Next.js 1:1)
Future<void> showA2ZLogoutSheet(BuildContext context) async {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: const Text('🚪', style: TextStyle(fontSize: 28)),
              ),
              const SizedBox(height: 14),
              Text(
                'تسجيل الخروج؟',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: A2Z.inkOf(ctx),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'ستنتهي جلستك على هذا الجهاز. أموالك وجيوبك تبقى كما هي بأمان تام.',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text(
                        'إلغاء',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final app = context.read<AppState>();
                        await app.logout();
                        if (context.mounted) {
                          Navigator.pushAndRemoveUntil(
                            context,
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                            (route) => false,
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE11D48),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text(
                        'خروج آمن',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
