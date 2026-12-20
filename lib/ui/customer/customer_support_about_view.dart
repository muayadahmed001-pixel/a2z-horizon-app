// ============================================================
// A2Z HORIZON — مركز الدعم والأسئلة الشائعة وحول المنصة (مطابقة Next.js 1:1)
// client-account.tsx: SupportSheet + AboutSheet
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme.dart';
import '../common/widgets.dart';
import 'customer_account_widgets.dart';

/// شاشة الدعم والمساعدة والأسئلة الشائعة (مطابقة لـ SupportSheet)
class CustomerSupportView extends StatefulWidget {
  const CustomerSupportView({super.key});

  @override
  State<CustomerSupportView> createState() => _CustomerSupportViewState();
}

class _CustomerSupportViewState extends State<CustomerSupportView> {
  final List<bool> _expandedFaq = [false, false, false, false];

  static const _faqs = [
    (
      'أين أموالي فعلياً؟',
      'كل مبلغ في محفظتك له مقابل حقيقي محفوظ في البنك أو الخزنة. المنصة لا تُقرض ولا تولّد نقوداً — أموالك تبقى لك بالكامل.',
    ),
    (
      'لماذا بعض العمليات لها فترة انتظار؟',
      'بيع الذهب والفضة يخضع لفترة انتظار 4 ساعات لضمان الأسعار العادلة والتسوية الآمنة مع الخزنة.',
    ),
    (
      'ما فائدة النقاط؟',
      'كل 100 نقطة = 1 دولار، تُستبدل من جيب المكافآت مباشرة إلى أي جيب نقدي لديك.',
    ),
    (
      'كيف أحمي حسابي؟',
      'كلمة مرور قوية + لا تشارك رمز التحقق + بلّغ فوراً عن أي نشاط مريب للدعم.',
    ),
  ];

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم نسخ $label: $text',
          style: const TextStyle(
            fontFamily: 'A2Z',
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: A2Z.primaryOf(context),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// يحوّل أي رقم هاتف إلى أرقام فقط (لمدخل wa.me)
  String _digits(String phone) => phone.replaceAll(RegExp(r'[^0-9]'), '');

  /// يفتح رابطاً خارجياً (هاتف/واتساب) مع رسالة ودية عند عدم توفر تطبيق
  Future<void> _launchExternal(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
      }
    } catch (_) {
      if (mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
    }
  }

  void _callHotline(String number) =>
      _launchExternal(Uri(scheme: 'tel', path: _digits(number)));

  void _openWhatsApp(String number) =>
      _launchExternal(Uri.parse('https://wa.me/${_digits(number)}'));

  @override
  Widget build(BuildContext context) {
    return A2ZMiniScreen(
      title: 'الدعم والمساعدة',
      icon: '💬',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // بطاقة تواصل معنا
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
                // ترويسة
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: A2Z.primaryOf(context).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.support_agent_rounded,
                        size: 18,
                        color: A2Z.primaryOf(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تواصل معنا',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'فريق الدعم متاح يومياً 8ص - 10م',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 11,
                              color: A2Z.ink3Of(context),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // الخط الساخن — يفتح تطبيق الاتصال (نسخ الرقم بالضغط المطوّل)
                InkWell(
                  onTap: () => _callHotline('8008005'),
                  onLongPress: () => _copyToClipboard('8008005', 'الخط الساخن'),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: A2Z
                                .primaryOf(context)
                                .withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.phone_in_talk_rounded,
                            size: 18,
                            color: A2Z.primaryOf(context),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الخط الساخن الموحد',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'مجاني من كل الشبكات — اضغط للاتصال',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  color: A2Z.ink3Of(context),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '800-8005',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                textDirection: TextDirection.ltr,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // واتساب الدعم — يفتح واتساب (نسخ الرقم بالضغط المطوّل)
                InkWell(
                  onTap: () => _openWhatsApp('+9678008005'),
                  onLongPress: () =>
                      _copyToClipboard('+9678008005', 'واتساب الدعم'),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: A2Z.okSoftOf(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.chat_rounded,
                            size: 18,
                            color: A2Z.okOf(context),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'واتساب الدعم',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'رد سريع خلال دقائق — اضغط للفتح',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  color: A2Z.ink3Of(context),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: A2Z.okSoftOf(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '+967 800 8005',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: A2Z.okOf(context),
                                ),
                                textDirection: TextDirection.ltr,
                              ),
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

          const SizedBox(height: 14),

          // بطاقة الأسئلة الشائعة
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
                // ترويسة
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: A2Z.primaryOf(context).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.help_outline_rounded,
                        size: 18,
                        color: A2Z.primaryOf(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'أسئلة شائعة',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // قوائم الأسئلة
                ...List.generate(_faqs.length, (idx) {
                  final item = _faqs[idx];
                  final isExp = _expandedFaq[idx];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isExp
                          ? A2Z.softBgOf(context)
                          : A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isExp
                            ? A2Z.brandTextOf(context)
                            : A2Z.lineOf(context),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // حالة التوسيع معلنة لقارئ الشاشة (كانت InkWell بلا دلالة)
                        Semantics(
                          container: true,
                          button: true,
                          label: item.$1,
                          hint: isExp ? 'إخفاء الإجابة' : 'عرض الإجابة',
                          expanded: isExp,
                          onTap: () =>
                              setState(() => _expandedFaq[idx] = !isExp),
                          excludeSemantics: true,
                          child: InkWell(
                            key: ValueKey('customer-faq-$idx'),
                            onTap: () =>
                                setState(() => _expandedFaq[idx] = !isExp),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.$1,
                                      style: TextStyle(
                                        fontFamily: 'A2Z',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: A2Z.inkOf(context),
                                      ),
                                    ),
                                  ),
                                  AnimatedRotation(
                                    duration: const Duration(milliseconds: 200),
                                    turns: isExp ? 0.5 : 0,
                                    child: Icon(
                                      Icons.keyboard_arrow_down,
                                      size: 20,
                                      color: A2Z.ink3Of(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (isExp) ...[
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 14,
                              right: 14,
                              bottom: 12,
                            ),
                            child: Text(
                              item.$2,
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 11.5,
                                height: 1.55,
                                color: A2Z.ink3Of(context),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// شاشة حول المنصة والقاعدة الذهبية (مطابقة لـ AboutSheet)
class CustomerAboutView extends StatelessWidget {
  const CustomerAboutView({super.key});

  /// إصدار التطبيق الحقيقي (يُعرض '—' عند تعذر القراءة)
  static final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return A2ZMiniScreen(
      title: 'حول المنصة',
      icon: 'ℹ️',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // بطاقة الشعار والنسخة الفاخرة
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF42A5F5),
                  Color(0xFF1976D2),
                  Color(0xFF0D47A1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: A2Z.primaryOf(context).withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                const Text(
                  'A2Z',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'منصة الأمانة والمقاصة',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12.5,
                    color: Color(0xFFE3F2FD),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: FutureBuilder<PackageInfo>(
                    future: _packageInfo,
                    builder: (context, snap) => Text(
                      snap.hasData
                          ? 'الإصدار ${snap.data!.version} (${snap.data!.buildNumber})'
                          : (snap.hasError ? 'الإصدار —' : 'الإصدار …'),
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // بطاقة القاعدة الذهبية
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
                // ترويسة
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: A2Z.gold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.balance_rounded,
                        size: 18,
                        color: A2Z.goldDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'القاعدة الذهبية',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'المعادلة التي لا تُكسر',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 11,
                              color: A2Z.ink3Of(context),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // إطار المعادلة الذهبي
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context), width: 1.5),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '1101 ≡ 2101 + … + 2105',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: A2Z.inkOf(context),
                          letterSpacing: 0.5,
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'أصول النقد لدى المنصة تساوي التزاماتها تجاه المحافظ دائماً — أي فرق ولو قرشاً واحداً يوقف النظام تلقائياً ويُفتح تحقيق.',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 11,
                          height: 1.5,
                          color: A2Z.ink3Of(context),
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // شبكة المبادئ الثلاثة — أيقونات مادية بدل الإيموجي
                Row(
                  children: [
                    _buildPillarBox(
                      context,
                      Icons.block_rounded,
                      'لا إقراض',
                      A2Z.destructiveOf(context),
                    ),
                    const SizedBox(width: 8),
                    _buildPillarBox(
                      context,
                      Icons.block_rounded,
                      'لا فوائد',
                      A2Z.destructiveOf(context),
                    ),
                    const SizedBox(width: 8),
                    _buildPillarBox(
                      context,
                      Icons.verified_rounded,
                      'أموالك محفوظة بالكامل',
                      A2Z.okOf(context),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // بطاقة مواصفات المنصة والرقابة
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Column(
              children: [
                const A2ZKVRow(
                  label: 'تسجيل العمليات',
                  value: 'توثيق دقيق لكل عملية',
                ),
                Divider(height: 1, color: A2Z.lineOf(context)),
                const A2ZKVRow(
                  label: 'دقة المبالغ',
                  value: 'Decimal دقيقة — لا Float',
                ),
                Divider(height: 1, color: A2Z.lineOf(context)),
                const A2ZKVRow(
                  label: 'الحماية من التكرار',
                  value: 'Idempotency لكل عملية',
                ),
                Divider(height: 1, color: A2Z.lineOf(context)),
                A2ZKVRow(label: 'الفحص الرقابي', value: '8 فحوص يومية'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillarBox(
    BuildContext context,
    IconData icon,
    String title,
    Color tint,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 20, color: tint),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: A2Z.inkOf(context),
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }
}
