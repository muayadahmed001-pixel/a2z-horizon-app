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

  /// v16.19: رقم حساب محلي أُنشئ في هذه الشاشة ولم يكتمل تحقق رقمه —
  /// «رجوع وتغيير الرقم» يلغي هذا التسجيل المعلَّق فلا يبقى حساب على رقم
  /// كُتب خطأً. (null في مسار الخادم وفي الدخول بحساب معلَّق قائم)
  String? _localPendingPhone;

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
      // v16.19: رمز معروض من محاولة سابقة لا يبقى إن كان هذا الرمز يصل برسالة
      final devCode = (r.data as Map?)?['devCode']?.toString();
      setState(() {
        _mode = 'otp';
        _otpCtrl.clear();
        _offlineOtp = null;
        _localPendingPhone = null;
        // رسالة إرشادية محايدة — ليست خطأ
        _info = 'يرجى إدخال رمز التحقق المرسل إلى رقم هاتفك';
        // تدقيق 04/12: الخادم في وضع بلا مزوّد SMS يعيد devCode — نعرضه
        // للمستخدم بدل انتظار SMS لن يصل أبداً (نفس سلوك مسار التسجيل)
        if (devCode != null && devCode.isNotEmpty) {
          _offlineOtp = devCode;
          // v16.19: الرمز إما من خادم بلا مزوّد رسائل أو من بيانات الجهاز
          _info = app.serverOnline ? 'وضع التطوير — رمز التحقق: $devCode' : 'الوضع المحلي — رمز التحقق: $devCode';
        }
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
      final devCode = (r.data as Map?)?['devCode']?.toString();
      _offlineOtp = (devCode != null && devCode.isNotEmpty) ? devCode : null;
      // v16.19: الحساب أُنشئ على بيانات الجهاز ولم يكتمل تحقق رقمه — الرجوع
      // لتغيير الرقم يلغيه. على الخادم يبقى الطلب المعلَّق هناك كما هو
      _localPendingPhone = app.serverOnline ? null : phone;
      // v16.19 (تدقيق): حين يُعرض الرمز على الشاشة (وضع التطوير أو الوضع
      // المحلي) لم تُرسل أي رسالة إلى الرقم — فلا يُقال «أرسلنا»
      _info = _offlineOtp != null
          ? 'أنشأنا الحساب — أدخل رمز التحقق المعروض أدناه لإكمال التسجيل'
          : 'أرسلنا رمز تحقق إلى رقمك — أدخله أدناه لإكمال إنشاء الحساب';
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

  /// v16.19: «رجوع وتغيير الرقم» — بعد تسجيل على بيانات الجهاز يلغي التسجيل
  /// المعلَّق (حساب غير موثَّق الرقم بلا رصيد ولا حركات) فلا يبقى على الجهاز
  /// حساب على رقم كُتب خطأً. في بقية الحالات الرجوع لا يمس أي حساب.
  Future<void> _leaveOtpMode() async {
    final pending = _localPendingPhone;
    String note = '';
    if (pending != null) {
      final r = await context.read<AppState>().abandonLocalRegistration(pending);
      note = r.ok ? 'أُلغي التسجيل المعلَّق للرقم $pending — أدخل الرقم الصحيح' : '';
    }
    if (!mounted) return;
    setState(() {
      _mode = 'login';
      _info = note;
      _error = '';
      _offlineOtp = null;
      _localPendingPhone = null;
    });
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
                        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white,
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
                          // v16.9.3 (REQ العميل): زر البصمة صار داخل حقل كلمة المرور
                          // نفسه (أيقونة صغيرة سهلة الوصول) — لا بطاقة كبيرة أعلى الحقول؛
                          // والرمز السري المحفوظ رابط صغير أسفل زر الدخول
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
                            Text(
                              'أدخل رمز التحقق',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                            ),
                            const SizedBox(height: 4),
                            // v16.19: حين يُعرض الرمز أدناه لم تُرسل رسالة إلى الرقم
                            Text(
                              _offlineOtp != null
                                  ? 'لم نرسل رسالة إلى ${_phoneCtrl.text} — استخدم الرمز المعروض أدناه'
                                  : 'أرسلنا رمز التحقق إلى ${_phoneCtrl.text}',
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
                                  // الوضع المحلي (بلا اتصال بالخادم) يُوصف كما هو؛
                                  // أما اتصال ناجح بخادم بلا مزوّد رسائل فهو وضع التطوير
                                  context.read<AppState>().serverOnline
                                      ? 'وضع التطوير (بلا مزوّد SMS): رمز التحقق هو $_offlineOtp'
                                      : 'الوضع المحلي (بلا اتصال بالخادم): رمز التحقق هو $_offlineOtp',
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
                                fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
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
                              onPressed: _leaveOtpMode,
                              // arrow_back يُعكس تلقائياً في RTL (يشير يميناً) — بلا أسهم نصية
                              icon: const Icon(Icons.arrow_back_rounded, size: 16),
                              label: Text('رجوع وتغيير الرقم', style: TextStyle(color: A2Z.ink3Of(context), fontWeight: FontWeight.w700, fontSize: 12)),
                            ),
                          ] else ...[
                            // شريط التبديل بين الدخول وحساب جديد
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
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
                                  fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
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
                                // v16.19 (تدقيق): في التسجيل تتبع البادئة دولة الإقامة المختارة
                                // — كانت +967 ثابتة حتى مع اختيار السعودية أو الإمارات
                                prefixIcon: const Icon(Icons.call_rounded, size: 18, color: A2Z.primary),
                                prefixText: '‪${_mode == 'register' ? (Countries.dial[_country] ?? '+967') : '+967'}‬  ',
                                prefixStyle: TextStyle(fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontSize: 14, fontFamily: 'A2Z'),
                                filled: true,
                                fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // حقل كلمة المرور — زر البصمة داخل الحقل (نمط جيب):
                            // صغير، بجانب عين إظهار/إخفاء، بنفس الجلسة المحفوظة
                            TextField(
                              controller: _passCtrl,
                              obscureText: _obscurePass,
                              decoration: InputDecoration(
                                labelText: 'كلمة المرور',
                                helperText: _mode == 'register' ? '6 أحرف على الأقل' : null,
                                prefixIcon: const Icon(Icons.lock_outline, color: A2Z.primary),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // v16.9.3: الدخول بالبصمة من مكانها الطبيعي — داخل حقل كلمة المرور
                                    if (_mode == 'login' && !_quickLoading && _remembered && _bioAvailable)
                                      IconButton(
                                        tooltip: 'الدخول بالبصمة',
                                        visualDensity: VisualDensity.compact,
                                        icon: _busy
                                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.2, color: A2Z.primary))
                                            : const Icon(Icons.fingerprint_rounded, size: 24, color: A2Z.primary),
                                        onPressed: _busy ? null : _quickLoginBiometric,
                                      ),
                                    IconButton(
                                      tooltip: _obscurePass ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(_obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: A2Z.ink3Of(context)),
                                      onPressed: () => setState(() => _obscurePass = !_obscurePass),
                                    ),
                                  ],
                                ),
                                filled: true,
                                fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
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
                            const SizedBox(height: 8),
                            // v16.9.3: الدخول السريع بالرمز السري المحفوظ — رابط صغير
                            // أسفل زر الدخول (بديل البطاقة الكبيرة المحذوفة)
                            if (_mode == 'login' && !_quickLoading && _remembered && _pinAvailable)
                              Center(
                                child: TextButton.icon(
                                  onPressed: _busy ? null : _quickLoginPin,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    minimumSize: const Size(0, 34),
                                  ),
                                  icon: const Icon(Icons.pin_rounded, size: 16, color: A2Z.primary),
                                  label: const Text(
                                    'الدخول السريع بالرمز السري المحفوظ',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.primary),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),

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
