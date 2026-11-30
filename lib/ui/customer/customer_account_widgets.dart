// ============================================================
// A2Z HORIZON — مكونات مشتركة لمركز الحساب والإعدادات
// مطابقة لـ client-account.tsx و bits.tsx
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';


const Map<String, String> kCountryAr = {
  'YE': 'اليمن 🇾🇪',
  'SA': 'السعودية 🇸🇦',
  'US': 'أمريكا 🇺🇸',
  'AE': 'الإمارات 🇦🇪',
  'EG': 'مصر 🇪🇬',
  'JO': 'الأردن 🇯🇴',
  'KW': 'الكويت 🇰🇼',
  'GB': 'بريطانيا 🇬🇧',
  'DE': 'ألمانيا 🇩🇪',
  'TR': 'تركيا 🇹🇷',
};

const Map<String, String> kKycStatusAr = {
  'VERIFIED': 'موثّق بالكامل',
  'SUBMITTED': 'قيد المراجعة',
  'REJECTED': 'مرفوض',
  'UNVERIFIED': 'غير موثق',
  'PENDING': 'بانتظار المراجعة',
};

/// شاشة فرعية موحدة للإعدادات والحساب (مطابقة لـ MiniScreen في client-account.tsx)
class A2ZMiniScreen extends StatelessWidget {
  final String title;
  final String icon;
  final Widget child;
  final VoidCallback? onBack;

  const A2ZMiniScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE4E7EC))),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  InkWell(
                    onTap: onBack ?? () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE4E7EC)),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF0A1F44)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0A1F44),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(icon, style: const TextStyle(fontSize: 20)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}

/// سطر إعدادات تفاعلي (مطابق لـ SettingRow في Next.js)
class A2ZSettingRow extends StatelessWidget {
  final String icon;
  final String label;
  final String? sub;
  final VoidCallback? onClick;
  final bool danger;
  final Widget? badge;
  final Widget? trailing;

  const A2ZSettingRow({
    super.key,
    required this.icon,
    required this.label,
    this.sub,
    this.onClick,
    this.danger = false,
    this.badge,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onClick,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: danger ? A2Z.badSoftOf(context) : A2Z.primaryOf(context).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(icon, style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: danger ? A2Z.destructiveOf(context) : A2Z.inkOf(context),
                    ),
                  ),
                  if (sub != null && sub!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub!,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 11,
                        color: A2Z.inkSoftOf(context),
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              badge!,
            ],
            const SizedBox(width: 8),
            trailing ??
                Icon(
                  Icons.arrow_forward_ios, // RTL: يشير يساراً = «اذهب»
                  size: 13,
                  color: A2Z.ink3Of(context),
                ),
          ],
        ),
      ),
    );
  }
}

/// شريط تنبيه دلالي (مطابق لـ a2z-banner في Next.js)
class A2ZBanner extends StatelessWidget {
  final String icon;
  final String title;
  final String text;
  final String tone; // 'info', 'warn', 'bad', 'ok'

  const A2ZBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.tone = 'info',
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Color titleColor;
    Color textColor;

    switch (tone) {
      case 'bad':
        bg = const Color(0xFFFEF2F2);
        border = const Color(0xFFFECACA);
        titleColor = const Color(0xFF991B1B);
        textColor = const Color(0xFFB91C1C);
        break;
      case 'warn':
        bg = const Color(0xFFFFFBEB);
        border = const Color(0xFFFDE68A);
        titleColor = const Color(0xFF92400E);
        textColor = const Color(0xFFB45309);
        break;
      case 'ok':
        bg = const Color(0xFFF0FDF4);
        border = const Color(0xFFBBF7D0);
        titleColor = const Color(0xFF166534);
        textColor = const Color(0xFF15803D);
        break;
      case 'info':
      default:
        bg = const Color(0xFFEFF6FF);
        border = const Color(0xFFBFDBFE);
        titleColor = const Color(0xFF1E40AF);
        textColor = const Color(0xFF1D4ED8);
        break;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 10.5,
                    height: 1.45,
                    color: textColor.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// إيصال نجاح احترافي (مطابق لـ SuccessReceipt في Next.js)
class A2ZSuccessReceipt extends StatelessWidget {
  final String title;
  final String? subtitle;

  const A2ZSuccessReceipt({
    super.key,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF34D399), Color(0xFF059669)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF059669).withValues(alpha: 0.35),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.check, size: 44, color: Colors.white),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0A1F44),
            ),
            textAlign: TextAlign.center,
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// سطر مفتاح-قيمة للملف الشخصي (مطابق لـ Row في Next.js)
class A2ZKVRow extends StatelessWidget {
  final String label;
  final String value;
  final bool ltr;

  const A2ZKVRow({
    super.key,
    required this.label,
    required this.value,
    this.ltr = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 12,
              color: Color(0xFF94A3B8),
              fontWeight: FontWeight.w600,
            ),
          ),
          Directionality(
            textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
            child: Text(
              value,
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0A1F44),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
