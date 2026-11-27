// ============================================================
// A2Z HORIZON — شاشة الدخول والتسجيل والانضمام التجاري
// (مطابقة 1:1 لـ auth-view.tsx في Next.js — الثيم الأزرق الملكي الفاخر)
// ============================================================
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../data/seed.dart';
import '../../state/app_state.dart';
import '../common/join_flow_sheet.dart';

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

  // Login & Register fields
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  String _country = 'YE';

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
    if (phone.isEmpty || pass.isEmpty) {
      setState(() => _error = 'يرجى إدخال رقم الهاتف وكلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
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
        _error = 'يرجى إدخال رمز التحقق المرسل إلى رقم هاتفك';
      });
    }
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
    }
  }

  void _openJoinFlowSheet() {
    JoinFlowSheet.show(context, onDone: () {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إرسال طلب انضمام منشأتك بنجاح ✓ يمكنك الآن تسجيل الدخول برقمك لمتابعة حالة الطلب من شاشة الأنشطة.'),
            backgroundColor: Color(0xFF16A34A),
            duration: Duration(seconds: 4),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: A2Z.royalBlueGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ============ 1) شعار A2Z والرأس الأنيق (مطابقة auth-view.tsx) ============
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.15),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.6),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.account_balance_rounded, size: 36, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'A2Z HORIZON',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        fontFamily: 'A2Z',
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أموالك بأمان\nمن الألف إلى الياء',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFBBDEFB),
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'محفظة متعددة العملات، ذهب وفضة حقيقية، سوق تجاري، وعائلة عبر الحدود — أموالك محفوظة بالكامل ويمكن مراجعة كل عملية في أي وقت.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFE3F2FD),
                        fontSize: 11.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ============ 2) بطاقة معاينة الجيوب الأربعة والقاعدة الذهبية (مطابقة auth-view.tsx) ============
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              Text('جيوبك الأربعة — لكل عملة جيب', style: TextStyle(color: Color(0xFFE3F2FD), fontSize: 10.5, fontWeight: FontWeight.w800)),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.lock_rounded, size: 12, color: Color(0xFFBBDEFB)),
                                  SizedBox(width: 4),
                                  Text('مقاصة فورية', style: TextStyle(color: Color(0xFFBBDEFB), fontSize: 10, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _pocketMiniBox(code: 'YER', label: 'ريال'),
                              const SizedBox(width: 6),
                              _pocketMiniBox(code: 'SAR', label: 'ريال'),
                              const SizedBox(width: 6),
                              _pocketMiniBox(code: 'USD', label: 'دولار'),
                              const SizedBox(width: 6),
                              _pocketMiniBox(code: 'AU', label: 'ذهب'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: const [
                                Text('القاعدة الذهبية', style: TextStyle(color: Color(0xFFE3F2FD), fontSize: 10.5, fontWeight: FontWeight.w700)),
                                Text('1101 = 2101+2105', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'A2Z'), textDirection: TextDirection.ltr),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // شريط الضمان الثلاثي
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.account_balance_rounded, size: 13, color: Color(0xFFBBDEFB)),
                        SizedBox(width: 3),
                        Text('أموالك محفوظة بالكامل', style: TextStyle(color: Color(0xFFBBDEFB), fontSize: 9.5, fontWeight: FontWeight.w600)),
                        Padding(padding: EdgeInsets.symmetric(horizontal: 5), child: Text('•', style: TextStyle(color: Color(0xFF64B5F6)))),
                        Icon(Icons.receipt_long_rounded, size: 13, color: Color(0xFFBBDEFB)),
                        SizedBox(width: 3),
                        Text('كل عملية موثقة', style: TextStyle(color: Color(0xFFBBDEFB), fontSize: 9.5, fontWeight: FontWeight.w600)),
                        Padding(padding: EdgeInsets.symmetric(horizontal: 5), child: Text('•', style: TextStyle(color: Color(0xFF64B5F6)))),
                        Icon(Icons.block_rounded, size: 13, color: Color(0xFFBBDEFB)),
                        SizedBox(width: 3),
                        Text('لا فوائد', style: TextStyle(color: Color(0xFFBBDEFB), fontSize: 9.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ============ 3) بطاقة الدخول / التسجيل البيضاء الفاخرة ============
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
                              style: const TextStyle(fontSize: 12, color: A2Z.ink3),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _otpCtrl,
                              keyboardType: TextInputType.number,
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
                            TextButton(
                              onPressed: () => setState(() => _mode = 'login'),
                              child: const Text('← رجوع وتغيير الرقم', style: TextStyle(color: A2Z.ink3, fontWeight: FontWeight.w700, fontSize: 12)),
                            ),
                          ] else ...[
                            // العنوان الفرعي حسب الوضع
                            Text(
                              _mode == 'login' ? 'مرحباً بعودتك' : 'أنشئ محفظتك',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0D47A1)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _mode == 'login' ? 'أمانتك محفوظة — سجّل دخولك للمتابعة' : 'دقيقة واحدة وتبدأ رحلتك المالية الكاملة',
                              style: const TextStyle(fontSize: 12, color: A2Z.ink3),
                            ),
                            const SizedBox(height: 16),

                            // شريط التبديل بين الدخول وحساب جديد (Segments)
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
                                    }),
                                  ),
                                  _modeSegment(
                                    label: 'حساب جديد',
                                    active: _mode == 'register',
                                    onTap: () => setState(() {
                                      _mode = 'register';
                                      _error = '';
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
                                  hintText: 'مثال: زياد بن خالد ليث',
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
                                  labelText: 'دولة الإقامة (ثابتة)',
                                  helperText: 'تُحدد عملات جيوبك وخزنة معادن دولتك',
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
                                prefixIcon: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                  margin: const EdgeInsets.only(left: 8),
                                  decoration: const BoxDecoration(
                                    border: Border(right: BorderSide(color: Color(0xFFCFD8DC))),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.call_rounded, size: 15, color: Color(0xFF0D47A1)),
                                      SizedBox(width: 4),
                                      Text('+967', style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.ink, fontSize: 13), textDirection: TextDirection.ltr),
                                    ],
                                  ),
                                ),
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
                                  icon: Icon(_obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: A2Z.ink3),
                                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                                ),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 18),

                            // زر الدخول / التسجيل الأزرق الفاخر
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0D47A1),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _busy ? null : (_mode == 'login' ? _doLogin : _doRegister),
                              child: _busy
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'دخول آمن',
                                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                                        ),
                                        SizedBox(width: 8),
                                        Icon(Icons.arrow_forward_rounded, size: 20, color: Colors.white),
                                      ],
                                    ),
                            ),
                            const SizedBox(height: 16),

                            // فاصل "تملك منشأة تجارية؟"
                            Row(
                              children: [
                                const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Text('تملك منشأة تجارية؟', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.ink3)),
                                ),
                                const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // زر "انضم بنشاطك — سجّل منشأتك التجارية"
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
                                    'انضم بنشاطك — سجّل منشأتك التجارية',
                                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, color: Color(0xFF0D47A1), fontSize: 13),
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
                    const SizedBox(height: 14),

                    // ملاحظة الأمان المطابقة لـ Next.js
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.security_rounded, size: 15, color: Color(0xFFBBDEFB)),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'كل ريال في محفظتك مدعوم بنفس الريال في بنك حقيقي، وكل غرام ذهب محجوز في الخزنة — ميزان المراجعة = مجموع المحافظ = البنك، في كل ثانية.',
                              textAlign: TextAlign.start,
                              style: TextStyle(
                                color: Color(0xFFBBDEFB),
                                fontSize: 10.5,
                                height: 1.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ============ 4) شريط الحسابات التجريبية السريعة ============
                    // إصلاح تدقيق A3: الحسابات وكلمات المرور التجريبية تظهر في وضع
                    // التطوير فقط (kDebugMode) — إصدار المتجر لا يعرضها إطلاقاً
                    if (kDebugMode)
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
                                'حسابات تجريبية — اضغط للدخول الفوري بنقرة واحدة:',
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
                    const SizedBox(height: 12),
                  ],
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
              color: active ? const Color(0xFF0D47A1) : A2Z.ink3,
            ),
          ),
        ),
      ),
    );
  }

  static Widget _pocketMiniBox({required String code, required String label}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        alignment: Alignment.center,
        child: Column(
          children: [
            Text(code, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11, fontFamily: 'A2Z'), textDirection: TextDirection.ltr),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Color(0xFFBBDEFB), fontSize: 9.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}


