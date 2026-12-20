// ============================================================
// A2Z HORIZON — مكونات مشتركة لمركز الحساب والإعدادات
// مطابقة لـ client-account.tsx و bits.tsx
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../common/widgets.dart' show SectionHead;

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
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            border: Border(bottom: BorderSide(color: A2Z.lineOf(context))),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  // v16.30 (QA): زر رجوع 44×44 بتلميح — كان InkWell 40×40 بلا تسمية
                  IconButton(
                    tooltip: 'رجوع',
                    onPressed: onBack ?? () => Navigator.pop(context),
                    style: IconButton.styleFrom(
                      fixedSize: const Size(44, 44),
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                      backgroundColor: A2Z.surfaceOf(context),
                      side: BorderSide(color: A2Z.lineOf(context)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      Icons.arrow_forward_ios,
                      size: 16,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: A2Z.inkOf(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    // v16.30 (QA): أيقونة Material بدل نص الإيموجي (💬/ℹ️ كانت تظهر كنص)
                    child: Icon(
                      SectionHead.iconForEmoji(icon),
                      size: 20,
                      color: A2Z.primaryOf(context),
                    ),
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
  // v16.9.12 (REQ العميل): «الايقونات استخدم ايقونات فلاتر وليس ايقونات نصية»
  // — يقبل IconData مباشرة أو إيموجي تُحوَّل تلقائياً لأيقونة فلاتر عبر
  // SectionHead.iconForEmoji — لا يبقى أي إيموجي نصي معروض في الصفوف
  final dynamic icon;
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
    final IconData iconData = icon is IconData
        ? (icon as IconData)
        : SectionHead.iconForEmoji(icon.toString());
    final rowColor = danger
        ? A2Z.destructiveOf(context)
        : A2Z.primaryOf(context);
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
                color: danger
                    ? A2Z.badSoftOf(context)
                    : A2Z.primaryOf(context).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(iconData, size: 20, color: rowColor),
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
                      color: danger
                          ? A2Z.destructiveOf(context)
                          : A2Z.inkOf(context),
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
            if (badge != null) ...[const SizedBox(width: 8), badge!],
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
  // v16.9.12 (REQ العميل): أيقونات فلاتر بدل الإيموجي النصية + ألوان الثيم
  // المتكيفة بدل الألوان الفاتحة الثابتة التي تنكسر في الوضع الليلي
  final dynamic icon;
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
        bg = A2Z.badSoftOf(context);
        border = A2Z.destructiveOf(context).withValues(alpha: 0.35);
        titleColor = A2Z.destructiveOf(context);
        textColor = A2Z.destructiveOf(context);
        break;
      case 'warn':
        bg = A2Z.warnSoftOf(context);
        border = A2Z.warnOf(context).withValues(alpha: 0.35);
        titleColor = A2Z.warnOf(context);
        textColor = A2Z.warnOf(context);
        break;
      case 'ok':
        bg = A2Z.okSoftOf(context);
        border = A2Z.okOf(context).withValues(alpha: 0.35);
        titleColor = A2Z.okOf(context);
        textColor = A2Z.okOf(context);
        break;
      case 'info':
      default:
        bg = A2Z.primaryOf(context).withValues(alpha: 0.07);
        border = A2Z.primaryOf(context).withValues(alpha: 0.25);
        titleColor = A2Z.brandTextOf(context);
        textColor = A2Z.brandTextOf(context);
        break;
    }

    final IconData iconData = icon is IconData
        ? (icon as IconData)
        : SectionHead.iconForEmoji(icon.toString());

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
          Icon(iconData, size: 20, color: titleColor),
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

  const A2ZSuccessReceipt({super.key, required this.title, this.subtitle});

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
              gradient: LinearGradient(
                colors: [
                  A2Z.okOf(context).withValues(alpha: 0.8),
                  A2Z.okOf(context),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: A2Z.okOf(context).withValues(alpha: 0.35),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.check,
              size: 44,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.black
                  : Colors.white,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
            textAlign: TextAlign.center,
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12,
                color: A2Z.inkSoftOf(context),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12,
                color: A2Z.ink3Of(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Directionality(
            textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
            child: Flexible(
              child: Text(
                value,
                textAlign: ltr ? TextAlign.left : TextAlign.right,
                softWrap: true,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: A2Z.inkOf(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
