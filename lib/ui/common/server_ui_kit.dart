// ============================================================
// A2Z HORIZON — عناصر واجهة موحّدة للشاشات الخادمية الجديدة
// (السوق المتصل، نقطة البيع المتصلة، المخزون، الموافقات)
// الهدف: أن تبدو الشاشات الجديدة بنفس هوية A2Z الرسمية — أزرق ملكي/كحلي/
// ذهبي، بطاقات بيضاء بحدود وظلال خفيفة، عناوين w900، وأزرار بهوية التطبيق.
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../common/widgets.dart';

/// شريط تطبيق موحّد للشاشات الخادمية — بنفس نمط A2ZAppBar المعتمد في
/// أسطح التاجر والكاشير والإدارة (زر تبديل البوابة + زر الثيم).
class ServerPage extends StatelessWidget {
  final String title;
  final List<Widget>? actions;
  final Widget body;
  final Widget? floatingActionButton;

  const ServerPage({
    super.key,
    required this.title,
    this.actions,
    required this.body,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: A2ZAppBar(title: title, actions: actions),
      body: body,
      floatingActionButton: floatingActionButton,
    );
  }
}

/// عنوان قسم بنمط A2Z — w900 مع خط ذهبي صغير اختياري.
class ServerSectionHeader extends StatelessWidget {
  final String title;
  final IconData? icon;
  final String? subtitle;
  final Color? accent;

  const ServerSectionHeader({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? A2Z.inkOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: A2Z.primaryOf(context)),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 3, right: 38),
            child: Text(
              subtitle!,
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.4),
            ),
          ),
      ],
    );
  }
}

/// بطاقة A2Z — سطح أبيض بحدود وظل خفيف وزوايا 16.
class ServerCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Color? borderColor;

  const ServerCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin ?? const EdgeInsets.only(bottom: 12),
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color ?? A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(A2ZRadius.lg),
        border: Border.all(color: borderColor ?? A2Z.lineOf(context)),
        boxShadow: A2ZShadow.card(context),
      ),
      child: child,
    );
  }
}

/// شريط حالة خادمي — خطأ (أحمر) أو تنبيه (ذهبي) بنفس لغة A2Z.
class ServerNotice extends StatelessWidget {
  final String message;
  final bool error;

  const ServerNotice({super.key, required this.message, this.error = true});

  @override
  Widget build(BuildContext context) {
    final bg = error ? A2Z.badSoftOf(context) : A2Z.warnSoftOf(context);
    final fg = error ? A2Z.destructiveOf(context) : A2Z.warnOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(A2ZRadius.md),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
              size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// حالة فراغ موحّدة للشاشات الخادمية.
class ServerEmpty extends StatelessWidget {
  final String title;
  final String? sub;
  final IconData icon;

  const ServerEmpty({
    super.key,
    required this.title,
    this.sub,
    this.icon = Icons.inventory_2_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: A2Z.ink3Of(context)),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 14,
              color: A2Z.inkOf(context),
            ),
          ),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 24, right: 24),
              child: Text(
                sub!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

/// زر أساسي بنمط A2Z — زوايا 14 وخط عريض.
class ServerPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const ServerPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final child = Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
    );
    return SizedBox(
      width: double.infinity,
      child: icon == null
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(A2ZRadius.md),
                ),
              ),
              child: child,
            )
          : FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(A2ZRadius.md),
                ),
              ),
              label: child,
            ),
    );
  }
}

/// زر ثانوي بنمط A2Z — حدود وزوايا 14.
class ServerSecondaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const ServerSecondaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final child = Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
    );
    return SizedBox(
      width: double.infinity,
      child: icon == null
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(A2ZRadius.md),
                ),
              ),
              child: child,
            )
          : OutlinedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(A2ZRadius.md),
                ),
              ),
              label: child,
            ),
    );
  }
}

/// سطر معلومة داخل بطاقة — تسمية يسار وقيمة يمين بنمط A2Z.
class ServerInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;

  const ServerInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: A2Z.ink3Of(context)),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: valueColor ?? A2Z.inkOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
