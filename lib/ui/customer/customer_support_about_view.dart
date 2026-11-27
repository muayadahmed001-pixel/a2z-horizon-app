// ============================================================
// A2Z HORIZON — مركز الدعم والأسئلة الشائعة وحول المنصة (مطابقة Next.js 1:1)
// client-account.tsx: SupportSheet + AboutSheet
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
          style: const TextStyle(fontFamily: 'A2Z', fontSize: 13, fontWeight: FontWeight.w700),
        ),
        backgroundColor: const Color(0xFF0A1F44),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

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
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE4E7EC)),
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
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Text('☎️', style: TextStyle(fontSize: 18)),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تواصل معنا',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0A1F44),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'فريق الدعم متاح يومياً 8ص - 10م',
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
                const SizedBox(height: 16),

                // الخط الساخن
                InkWell(
                  onTap: () => _copyToClipboard('8008005', 'الخط الساخن'),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Text('📞', style: TextStyle(fontSize: 18)),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الخط الساخن الموحد',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0A1F44),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'مجاني من كل الشبكات',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  color: Color(0xFF94A3B8),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '800-8005',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF2563EB),
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // واتساب الدعم
                InkWell(
                  onTap: () => _copyToClipboard('+9678008005', 'واتساب الدعم'),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Text('💬', style: TextStyle(fontSize: 18)),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'واتساب الدعم',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0A1F44),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'رد سريع خلال دقائق',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  color: Color(0xFF94A3B8),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '+967 800 8005',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF059669),
                            ),
                            textDirection: TextDirection.ltr,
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
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE4E7EC)),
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
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Text('❓', style: TextStyle(fontSize: 18)),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'أسئلة شائعة',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0A1F44),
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
                      color: isExp ? const Color(0xFFF8FAFC) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isExp ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          onTap: () => setState(() => _expandedFaq[idx] = !isExp),
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.$1,
                                    style: const TextStyle(
                                      fontFamily: 'A2Z',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0A1F44),
                                    ),
                                  ),
                                ),
                                AnimatedRotation(
                                  duration: const Duration(milliseconds: 200),
                                  turns: isExp ? 0.5 : 0,
                                  child: const Icon(
                                    Icons.keyboard_arrow_down,
                                    size: 20,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isExp) ...[
                          Padding(
                            padding: const EdgeInsets.only(left: 14, right: 14, bottom: 12),
                            child: Text(
                              item.$2,
                              style: const TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 11.5,
                                height: 1.55,
                                color: Color(0xFF64748B),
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
                colors: [Color(0xFF42A5F5), Color(0xFF1976D2), Color(0xFF0D47A1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0D47A1).withValues(alpha: 0.25),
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
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Version 2.5.0',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    textDirection: TextDirection.ltr,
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
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE4E7EC)),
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
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Text('⚖️', style: TextStyle(fontSize: 18)),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'القاعدة الذهبية',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0A1F44),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'المعادلة التي لا تُكسر',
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
                const SizedBox(height: 14),

                // إطار المعادلة الذهبي
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFDF5),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
                  ),
                  child: const Column(
                    children: [
                      Text(
                        '1101 ≡ 2101 + … + 2105',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0A1F44),
                          letterSpacing: 0.5,
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'أصول النقد لدى المنصة تساوي التزاماتها تجاه المحافظ دائماً — أي فرق ولو قرشاً واحداً يوقف النظام تلقائياً ويُفتح تحقيق.',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 11,
                          height: 1.5,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // شبكة المبادئ الثلاثة
                Row(
                  children: [
                    _buildPillarBox('🚫', 'لا إقراض'),
                    const SizedBox(width: 8),
                    _buildPillarBox('🚫', 'لا فوائد'),
                    const SizedBox(width: 8),
                    _buildPillarBox('✅', 'أموالك محفوظة بالكامل'),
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
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE4E7EC)),
            ),
            child: const Column(
              children: [
                A2ZKVRow(label: 'تسجيل العمليات', value: 'توثيق دقيق لكل عملية'),
                Divider(height: 1, color: Color(0xFFF1F5F9)),
                A2ZKVRow(label: 'دقة المبالغ', value: 'Decimal دقيقة — لا Float'),
                Divider(height: 1, color: Color(0xFFF1F5F9)),
                A2ZKVRow(label: 'الحماية من التكرار', value: 'Idempotency لكل عملية'),
                Divider(height: 1, color: Color(0xFFF1F5F9)),
                A2ZKVRow(label: 'الفحص الرقابي', value: '8 فحوص يومية'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillarBox(String icon, String title) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0A1F44),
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
