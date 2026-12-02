// ============================================================
// A2Z HORIZON — شاشة الدخول والتسجيل (تصميم النشر الرسمي v15.2)
// نظيفة ومباشرة: شعار التطبيق الحقيقي + بطاقة دخول واحدة
// — حُذفت كل النصوص الداخلية غير المناسبة للنشر (معاينة الجيوب،
//   معادلة القيود، فقرات التدقيق) — هذه ليست واجهة مستخدم نهائي.
// ============================================================
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../core/app_lock.dart';
import '../../core/constants.dart';
import '../../core/pay_pin.dart';
import '../../core/theme.dart';
import '../../data/seed.dart';
import '../../state/app_state.dart';
import '../common/join_flow_sheet.dart';
import '../common/widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _mode = 'login'; // 'login', 'register', 'otp'
  bool _busy = false;
  bool _obscurePass = true;
  String _error = '';
  String _info = ''; // رسالة إرشادية محايدة (مثل "أدخل رمز التحقق") — ليست خطأ

  // Login & Register fields
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  String _country = 'YE';
  // إصلاح P1 (تدقيق الويب): في الوضع المحلي (بلا خادم) يُعرض رمز التحقق
  // المُصدَر أوفلاين للمستخدم — بديل SMS في البيئة المحلية/التجريبية
  String? _offlineOtp;

  // ============ v16.5 (REQ العميل): الدخول بالبصمة أو بالرمز السري ============
  // «حاليا أنا كمستخدم موثق مفروض ادخل بالرمز فقط او البصمه»
  bool _quickLoading = true;
  bool _remembered = false; // توجد جلسة محفوظة على الجهاز
  bool _bioAvailable = false; // البصمة مفعّلة من الإعدادات + يدعمها الجهاز
  bool _pinAvailable = false; // رمز الدفع السري مفعّل

  @override
  void initState() {
    super.initState();
    _refreshQuickAccess();
  }

  Future<void> _refreshQuickAccess() async {
    final app = context.read<AppState>();
    bool remembered = false, bio = false, pin = false;
    try {
      remembered = await app.hasRememberedSession;
      if (remembered) {
        bio = await AppLock.isBiometricEnabled && await AppLock.deviceSupportsBiometrics;
        pin = await PayPin.enabled;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _remembered = remembered;
      _bioAvailable = bio;
      _pinAvailable = pin;
      _quickLoading = false;
    });
  }

  Future<void> _quickLoginBiometric() async {
    if (_busy) return;
    setState(() => _error = '');
    final ok = await AppLock.unlock();
    if (!ok) {
      if (mounted) setState(() => _error = 'لم يتم التعرف على البصمة — حاول مجدداً أو ادخل بكلمة المرور');
      return;
    }
    await _doQuickLogin();
  }

  Future<void> _quickLoginPin() async {
    if (_busy || !mounted) return;
    setState(() => _error = '');
    final ok = await PayPin.prompt(context, reason: 'أدخل رمز الدفع للدخول السريع إلى جلستك المحفوظة');
    if (!ok) return;
    await _doQuickLogin();
  }

  Future<void> _doQuickLogin() async {
    if (!mounted) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final r = await app.quickLoginWithRemembered();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.ok) setState(() => _error = r.message);
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _quickFillAndLogin(Map<String, String> acc) {
    setState(() {
      _mode = 'login';
      _phoneCtrl.text = acc['phone'] ?? '';
      _passCtrl.text = Seed.passwordFor(acc);
      _error = '';
    });
    FocusScope.of(context).unfocus();
    _doLogin();
  }

  Future<void> _doLogin() async {
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final pass = _passCtrl.text;
    if (phone.length < 4) {
      setState(() => _error = 'يرجى إدخال رقم هاتف صالح (4 أرقام على الأقل)');
      return;
    }
    if (pass.isEmpty) {
      setState(() => _error = 'يرجى إدخال كلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
      _info = '';
    });
    final app = context.read<AppState>();
    final r = await app.login(phone, pass);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.ok) {
      setState(() => _error = r.message);
    } else if (r.data['needsOtp'] == true) {
      setState(() {
        _mode = 'otp';
        _otpCtrl.clear();
        // رسالة إرشادية محايدة — ليست خطأ
        _info = 'يرجى إدخال رمز التحقق المرسل إلى رقم هاتفك';
      });
    } else if (!app.serverOnline) {
      toast(context, 'تم الدخول بالوضع المحلي (دون اتصال بالخادم)');
    }
    // REQ العميل 30/11: دعوة ضبط رمز الدفع نُقلت إلى Shell (PayPin.maybeOfferSetup)
    // — لأن شاشة الدخول تُدمَّر بواسطة AnimatedSwitcher فور نجاح الدخول
    // فكان سياقها ميتاً وزر «الآن» لا يفعل شيئاً
  }

  Future<void> _doRegister() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final pass = _passCtrl.text;

    if (name.isEmpty) {
      setState(() => _error = 'يرجى إدخال الاسم الكامل');
      return;
    }
    if (phone.length < 4) {
      setState(() => _error = 'يرجى إدخال رقم هاتف صالح');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'كلمة المرور يجب أن تكون 6 أحرف على الأقل');
      return;
    }

    setState(() {
      _busy = true;
      _error = '';
      _info = '';
    });

    final app = context.read<AppState>();
    final r = await app.register(
      fullName: name,
      phone: phone,
      password: pass,
      countryCode: _country,
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (!r.ok) {
      setState(() => _error = r.message);
      return;
    }

    // الانتقال لشاشة التحقق
    setState(() {
      _mode = 'otp';
      _otpCtrl.clear();
      _error = '';
      _info = 'أرسلنا رمز تحقق إلى رقمك — أدخله أدناه لإكمال إنشاء الحساب';
      _offlineOtp = (r.data as Map?)?['devCode']?.toString();
    });
  }

  Future<void> _doVerifyOtp() async {
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final otp = _otpCtrl.text.trim();

    if (otp.length != 6) {
      setState(() => _error = 'يرجى إدخال رمز التحقق المكون من 6 أرقام');
      return;
    }

    setState(() {
      _busy = true;
      _error = '';
    });

    final app = context.read<AppState>();
    final r = await app.verifyOtp(phone, otp);
    if (!mounted) return;
    setState(() => _busy = false);

    if (!r.ok) {
      setState(() => _error = r.message);
    } else if (!app.serverOnline) {
      toast(context, 'تم الدخول بالوضع المحلي (دون اتصال بالخادم)');
    }
  }

  void _openJoinFlowSheet() {
    JoinFlowSheet.show(context, onDone: () {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم استلام طلب انضمام منشأتك ✓ (يُحفظ على الجهاز عند انقطاع الاتصال ويُرسل عند عودته) — يمكنك تسجيل الدخول لمتابعة حالة الطلب.'),
            backgroundColor: Color(0xFF16A34A),
            duration: Duration(seconds: 4),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // v16.5 إصلاح REQ العميل: «الكتابة ما تظهر لما قلبت الوضع» — شاشة الدخول
    // تُرسم بالثيم الفاتح دائماً (خلفيتها زرقاء وبطاقتها بيضاء ثابتة)؛ قلب
    // الوضع الليلي كان يقلب ألوان التسميات والأيقونات داخل البطاقة فتختفي
    return Theme(
      data: A2Z.theme(),
      child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: A2Z.royalBlueGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ============ 1) الشعار الرسمي للتطبيق (أيقونة A2Z الحقيقية) ============
                    Center(
                      child: Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: A2Z.gold.withValues(alpha: 0.9), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 22,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            width: 92,
                            height: 92,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'A2Z Super App',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                        fontFamily: 'A2Z',
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'محفظتك الآمنة — من الألف إلى الياء',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFBBDEFB),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ============ 2) بطاقة الدخول / التسجيل / التحقق ============
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 30,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // ============ v16.5: الدخول السريع بالبصمة أو الرمز ============
                          // «حاليا أنا كمستخدم موثق مفروض ادخل بالرمز فقط او البصمه»
                          // v16.9.1 (REQ العميل): تصميم مصغّر أنيق بنمط جيب —
                          // صف واحد رفيع بدل البطاقة الكبيرة: زر بصمة 44px
                          // بأيقونة 26 + تسمية سطرين + رقاقة «الرمز السري»
                          if (!_quickLoading && _remembered && (_bioAvailable || _pinAvailable)) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F8FE),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFDBEAFE), width: 1),
                              ),
                              child: Row(
                                children: [
                                  if (_bioAvailable)
                                    Material(
                                      color: const Color(0xFFE1EFFD),
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: _busy ? null : _quickLoginBiometric,
                                        child: SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: Center(
                                            child: _busy
                                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF1565C0)))
                                                : const Icon(Icons.fingerprint_rounded, size: 26, color: Color(0xFF1565C0)),
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'جلستك السابقة محفوظة',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1E3A5F)),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _bioAvailable ? 'المس الاصبع للدخول السريع' : 'ادخل بسرعة برمزك السري',
                                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_pinAvailable)
                                    Material(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(11),
                                      child: InkWell(
                                        onTap: _busy ? null : _quickLoginPin,
                                        borderRadius: BorderRadius.circular(11),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(11),
                                            border: Border.all(color: const Color(0xFFBFDBFE), width: 1.1),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.pin_rounded, size: 15, color: Color(0xFF1565C0)),
                                              SizedBox(width: 5),
                                              Text('الرمز السري', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1565C0))),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Center(
                              child: Text(
                                'أو استخدم رقم الهاتف وكلمة المرور بالأسفل',
                                style: TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],

                          if (_mode == 'otp') ...[
                            // شاشة التحقق OTP
                            Center(
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFF1976D2), width: 2),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(Icons.mark_email_read_rounded, size: 28, color: Color(0xFF0D47A1)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'أدخل رمز التحقق',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF153A60)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'أرسلنا رمز التحقق إلى ${_phoneCtrl.text}',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                            ),
                            if (_offlineOtp != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFF59E0B)),
                                ),
                                child: Text(
                                  'وضع محلي (بلا خادم): رمز التحقق هو $_offlineOtp',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            TextField(
                              controller: _otpCtrl,
                              keyboardType: TextInputType.number,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              autofocus: true,
                              textAlign: TextAlign.center,
                              maxLength: 6,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 8, fontFamily: 'A2Z'),
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: '••••••',
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFCFD8DC))),
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: A2Z.primary,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _busy ? null : _doVerifyOtp,
                              child: _busy
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Text('تحقق وادخل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                            ),
                            const SizedBox(height: 10),
                            TextButton.icon(
                              onPressed: () => setState(() {
                                _mode = 'login';
                                _info = '';
                                _error = '';
                              }),
                              // arrow_back يُعكس تلقائياً في RTL (يشير يميناً) — بلا أسهم نصية
                              icon: const Icon(Icons.arrow_back_rounded, size: 16),
                              label: Text('رجوع وتغيير الرقم', style: TextStyle(color: A2Z.ink3Of(context), fontWeight: FontWeight.w700, fontSize: 12)),
                            ),
                          ] else ...[
                            // شريط التبديل بين الدخول وحساب جديد
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  _modeSegment(
                                    label: 'تسجيل الدخول',
                                    active: _mode == 'login',
                                    onTap: () => setState(() {
                                      _mode = 'login';
                                      _error = '';
                                      _info = '';
                                    }),
                                  ),
                                  _modeSegment(
                                    label: 'حساب جديد',
                                    active: _mode == 'register',
                                    onTap: () => setState(() {
                                      _mode = 'register';
                                      _error = '';
                                      _info = '';
                                    }),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // حقول التسجيل الجديد فقط
                            if (_mode == 'register') ...[
                              TextField(
                                controller: _nameCtrl,
                                decoration: InputDecoration(
                                  labelText: 'الاسم الكامل',
                                  prefixIcon: const Icon(Icons.person_outline, color: A2Z.primary),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String>(
                                initialValue: _country,
                                decoration: InputDecoration(
                                  labelText: 'دولة الإقامة',
                                  prefixIcon: const Icon(Icons.public, color: A2Z.primary),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                items: Countries.all
                                    .map((c) => DropdownMenuItem(
                                          value: c,
                                          child: Text('${Countries.names[c]} (${Countries.currency[c]})'),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => _country = v ?? 'YE'),
                              ),
                              const SizedBox(height: 12),
                            ],

                            // حقل رقم الهاتف مع بادئة +967
                            TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, fontFamily: 'A2Z'),
                              decoration: InputDecoration(
                                labelText: 'رقم الهاتف',
                                hintText: '770000001',
                                // البادئة نص داخل الحقل (prefixText) حتى يطفو عنوان «رقم الهاتف»
                                // فوق الحقل كاملاً بدل تراكبه مع +967 (كانت تظهر فوقها)
                                prefixIcon: const Icon(Icons.call_rounded, size: 18, color: A2Z.primary),
                                prefixText: '+967  ',
                                prefixStyle: TextStyle(fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontSize: 14, fontFamily: 'A2Z'),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // حقل كلمة المرور
                            TextField(
                              controller: _passCtrl,
                              obscureText: _obscurePass,
                              decoration: InputDecoration(
                                labelText: 'كلمة المرور',
                                helperText: _mode == 'register' ? '6 أحرف على الأقل' : null,
                                prefixIcon: const Icon(Icons.lock_outline, color: A2Z.primary),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePass ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                                  icon: Icon(_obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: A2Z.ink3Of(context)),
                                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                                ),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 18),

                            // زر الدخول / التسجيل (نفس لون زر التحقق — A2Z.primary)
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: A2Z.primary,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _busy ? null : (_mode == 'login' ? _doLogin : _doRegister),
                              child: _busy
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : Text(
                                      _mode == 'login' ? 'تسجيل الدخول' : 'إنشاء الحساب',
                                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                                    ),
                            ),
                            const SizedBox(height: 16),

                            // فاصل + زر الانضمام التجاري
                            Row(
                              children: [
                                const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Text('تملك منشأة تجارية؟', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
                                ),
                                const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                              ],
                            ),
                            const SizedBox(height: 12),

                            OutlinedButton(
                              onPressed: _openJoinFlowSheet,
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Color(0xFF1E88E5), width: 1.4),
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                backgroundColor: const Color(0xFFE3F2FD).withValues(alpha: 0.35),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E88E5).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.storefront_rounded, size: 18, color: Color(0xFF0D47A1)),
                                  ),
                                  const SizedBox(width: 10),
                                  const Text(
                                    'سجّل منشأتك التجارية',
                                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, color: Color(0xFF0D47A1), fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // رسالة إرشادية محايدة (تحذير/معلومة) — منفصلة عن شريط الخطأ الأحمر
                          if (_info.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: A2Z.warnSoftOf(context),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline_rounded, size: 18, color: A2Z.warnOf(context)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _info,
                                      style: TextStyle(color: A2Z.warnOf(context), fontSize: 12, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          if (_error.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFEBEE),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFFCDD2)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFC62828)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _error,
                                      style: const TextStyle(color: Color(0xFFC62828), fontSize: 12, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // ============ 3) الحسابات التجريبية — وضع التطوير فقط ============
                    if (kDebugMode) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.bolt_rounded, size: 18, color: Color(0xFF90CAF9)),
                                SizedBox(width: 4),
                                Text(
                                  'حسابات تجريبية — دخول فوري بنقرة:',
                                  style: TextStyle(color: Color(0xFFE3F2FD), fontSize: 11.5, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: context.watch<AppState>().demoAccounts.map((acc) {
                                return ActionChip(
                                  avatar: const Icon(Icons.person_rounded, size: 16, color: Color(0xFF1976D2)),
                                  label: Text(
                                    '${acc['name']} (${Roles.labels[acc['role']] ?? acc['role']})',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                                  ),
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0xFFBBDEFB)),
                                  onPressed: () => _quickFillAndLogin(acc),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // ============ 4) مؤشر الإصدار — للتحقق الفوري من نسخة التطبيق المثبتة ============
                    const SizedBox(height: 16),
                    FutureBuilder<PackageInfo>(
                      future: PackageInfo.fromPlatform(),
                      builder: (context, snap) {
                        final v = snap.data;
                        return Text(
                          v == null ? '' : 'A2Z Horizon • v${v.version} (${v.buildNumber})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _modeSegment({required String label, required bool active, required VoidCallback onTap}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 13,
              color: active ? const Color(0xFF0D47A1) : A2Z.ink3Of(context),
            ),
          ),
        ),
      ),
    );
  }
}
