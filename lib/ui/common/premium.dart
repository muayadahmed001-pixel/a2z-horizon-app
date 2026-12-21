// ============================================================
// A2Z HORIZON — مكتبة الويدجت الاحترافية (Premium Design System)
// شريط تنقل سفلي عائم فاخر • بطاقات ناعمة • هياكل تحميل شيمر
// شرائح وأزرار متحركة • حالات فراغ أنيقة — كلها واعية بالثيم
// ============================================================
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/theme.dart';

// ============================================================
// 1) شريط التنقل السفلي الفاخر العائم (Premium Floating Dock)
//    - مؤشر منزلق متحرك خلف الأيقونة
//    - نبضة تكبير + اهتزاز لمسي عند التبديل
//    - شارات (Badge) للعدد غير المقروء
//    - خلفية زجاجية (Blur) واعية بالوضع الليلي
// ============================================================
class PremiumNavDestination {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
  const PremiumNavDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge = 0,
  });
}

class PremiumNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<PremiumNavDestination> destinations;
  /// v16.9.11 (REQ العميل): «البتم نفجيشن بار يكون كلهم نوع واحد احترافي» —
  /// false = شريط إجراءات خاصة بواجهة معينة بنفس التصميم تماماً لكن بلا
  /// مؤشر تحديد (كل العناصر إجراءات لا تبويبات)
  final bool showIndicator;

  const PremiumNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.destinations,
    this.showIndicator = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        height: 68,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xE6102A47)
                    : Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.black.withValues(alpha: 0.05),
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.45)
                        : cs.primary.withValues(alpha: 0.14),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final itemW = constraints.maxWidth / destinations.length;
                  // التطبيق RTL: العنصر صفر يظهر أقصى اليمين — لذا نحسب موضع المؤشر فيزيائياً
                  final pillW = itemW * 0.76;
                  final pillLeft = constraints.maxWidth -
                      (currentIndex + 1) * itemW +
                      (itemW - pillW) / 2;
                  return Stack(
                    children: [
                      // المؤشر المنزلق: كبسولة متوهجة تتحرك بين العناصر
                      // (يُخفى كلياً في وضع شريط الإجراءات showIndicator=false)
                      if (showIndicator)
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 340),
                          curve: Curves.fastEaseInToSlowEaseOut,
                          left: pillLeft,
                          top: 10,
                          width: pillW,
                          height: 48,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  cs.primary,
                                  isDark ? const Color(0xFF1565C0) : A2Z.gradB,
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(17),
                              boxShadow: [
                                BoxShadow(
                                  color: cs.primary.withValues(alpha: 0.38),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          for (int i = 0; i < destinations.length; i++)
                            _PremiumNavItem(
                              width: itemW,
                              item: destinations[i],
                              selected: showIndicator && i == currentIndex,
                              onTap: () {
                                if (showIndicator && i != currentIndex) {
                                  HapticFeedback.selectionClick();
                                } else if (!showIndicator) {
                                  HapticFeedback.selectionClick();
                                }
                                onTap(i);
                              },
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PremiumNavItem extends StatelessWidget {
  final double width;
  final PremiumNavDestination item;
  final bool selected;
  final VoidCallback onTap;

  const _PremiumNavItem({
    required this.width,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeColor = selected ? Colors.white : cs.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.12 : 1.0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    child: Icon(
                      selected ? item.activeIcon : item.icon,
                      size: selected ? 24 : 22,
                      color: activeColor,
                    ),
                  ),
                  if (item.badge > 0)
                    Positioned(
                      top: -5,
                      right: -9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        constraints: const BoxConstraints(minWidth: 17),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Colors.white, width: 1.4),
                        ),
                        child: Text(
                          item.badge > 99 ? '99+' : '${item.badge}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 240),
                style: TextStyle(
                  // ≥11 للقراءة (كان 10/10.5)
                  fontSize: selected ? 11.5 : 11,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                  color: selected ? Colors.white : cs.onSurfaceVariant,
                  height: 1.1,
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// 2) البطاقة الاحترافية الناعمة (تعمل في الوضعين تلقائياً)
// ============================================================
class PremiumCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final VoidCallback? onTap;
  final Color? color;
  final Border? border;

  const PremiumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = 18,
    this.onTap,
    this.color,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? cs.surface,
        borderRadius: BorderRadius.circular(radius),
        border: border ?? Border.all(color: cs.outline.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: card,
      ),
    );
  }
}

// ============================================================
// 3) هياكل التحميل (Shimmer Skeletons) — احترافية واعية بالثيم
// ============================================================
class SkeletonBox extends StatelessWidget {
  final double width;
  final double height;
  final double radius;
  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = 8,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.06),
      highlightColor: isDark ? Colors.white.withValues(alpha: 0.14) : Colors.black.withValues(alpha: 0.02),
      period: const Duration(milliseconds: 1300),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// هيكل تحميل كامل لبطاقة عملية/طلب
class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const SkeletonBox(width: 42, height: 42, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: double.infinity, height: 13, radius: 6),
                const SizedBox(height: 7),
                SkeletonBox(width: 130, height: 10, radius: 6),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const SkeletonBox(width: 62, height: 14, radius: 6),
        ],
      ),
    );
  }
}

/// قائمة هيكل تحميل كاملة
class SkeletonList extends StatelessWidget {
  final int count;
  const SkeletonList({super.key, this.count = 5});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [for (int i = 0; i < count; i++) const SkeletonListTile()],
    );
  }
}

// ============================================================
// 4) رأس القسم الاحترافي مع خط متدرج
// ============================================================
class PremiumSectionHead extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? sub;
  final Widget? action;
  const PremiumSectionHead({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cs.primary.withValues(alpha: 0.16), cs.primary.withValues(alpha: 0.06)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: cs.primary),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: cs.onSurface,
                    height: 1.2,
                  ),
                ),
                if (sub != null && sub!.isNotEmpty)
                  Text(
                    sub!,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: cs.onSurfaceVariant,
                      height: 1.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

// ============================================================
// 5) شريحة فلتر متحركة احترافية
// ============================================================
class PremiumFilterChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool active;
  final int? count;
  final VoidCallback onTap;
  const PremiumFilterChip({
    super.key,
    required this.label,
    this.icon,
    required this.active,
    this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          // هدف لمس ≥ 44dp
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: active ? cs.primary : cs.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? cs.primary : cs.outline.withValues(alpha: 0.7),
            ),
            boxShadow: active
                ? [BoxShadow(color: cs.primary.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 3))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: active ? Colors.white : cs.onSurfaceVariant),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: active ? Colors.white : cs.onSurfaceVariant,
                ),
              ),
              if (count != null && count! > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: active ? Colors.white.withValues(alpha: 0.25) : cs.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: active ? Colors.white : cs.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// 6) حالة فراغ احترافية أنيقة
// ============================================================
class PremiumEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? sub;
  final Widget? action;
  const PremiumEmpty({
    super.key,
    this.icon = Icons.inbox_rounded,
    required this.title,
    this.sub,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
                border: Border.all(color: cs.primary.withValues(alpha: 0.18)),
              ),
              child: Icon(icon, size: 36, color: cs.primary.withValues(alpha: 0.75)),
            )
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .scaleXY(begin: 0.96, end: 1.03, duration: const Duration(milliseconds: 2200), curve: Curves.easeInOut),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: cs.onSurface),
            ),
            if (sub != null) ...[
              const SizedBox(height: 6),
              Text(
                sub!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.6),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 7) بطاقة إحصائية صغيرة (Stat Tile)
// ============================================================
class PremiumStatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? tint;
  const PremiumStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = tint ?? cs.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: c),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 8) مبدّل مقسّم (Segmented Toggle) احترافي متحرك
// ============================================================
class PremiumSegmented extends StatelessWidget {
  final List<(String, IconData)> options;
  final int index;
  final ValueChanged<int> onChanged;
  const PremiumSegmented({
    super.key,
    required this.options,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          for (int i = 0; i < options.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (i != index) {
                    HapticFeedback.selectionClick();
                    onChanged(i);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: i == index ? cs.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index
                        ? [BoxShadow(color: cs.primary.withValues(alpha: 0.30), blurRadius: 8, offset: const Offset(0, 3))]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        options[i].$2,
                        size: 15,
                        color: i == index ? Colors.white : cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          options[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: i == index ? Colors.white : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// 9) بطاقة تنبيه احترافية (Info / Warning / Success / Error)
// ============================================================
enum PremiumAlertType { info, warning, success, danger }

class PremiumAlert extends StatelessWidget {
  final PremiumAlertType type;
  final String title;
  final String? message;
  final IconData? icon;
  final Widget? action;
  const PremiumAlert({
    super.key,
    required this.type,
    required this.title,
    this.message,
    this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    late final Color c;
    late final IconData ic;
    switch (type) {
      case PremiumAlertType.info:
        c = cs.primary;
        ic = Icons.info_rounded;
      case PremiumAlertType.warning:
        c = A2Z.warnOf(context); // v16.42: تحذير الهوية المتكيف بدل الزوج اليدوي FBBF24/B45309
        ic = Icons.warning_amber_rounded;
      case PremiumAlertType.success:
        c = isDark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32);
        ic = Icons.check_circle_rounded;
      case PremiumAlertType.danger:
        c = isDark ? const Color(0xFFF87171) : const Color(0xFFC62828);
        ic = Icons.error_rounded;
    }
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon ?? ic, size: 17, color: c),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: c),
                ),
                if (message != null && message!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    message!,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.55),
                  ),
                ],
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

// ============================================================
// 10) شارة حالة احترافية (Status Badge)
// ============================================================
class PremiumStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const PremiumStatusBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: color),
      ),
    );
  }
}

// ============================================================
// 11) زر إجراء رئيسي متدرج متحرك
// ============================================================
class PremiumGradientButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? colorEnd;
  final bool busy;
  const PremiumGradientButton({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.color,
    this.colorEnd,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? A2Z.primary;
    final c2 = colorEnd ?? A2Z.gradB;
    final bool enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: onPressed == null ? 0.55 : 1,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [c, c2],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(color: c.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 5)),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              // أثناء التنفيذ يُعطّل النقر لمنع الإرسال المزدوج
              onTap: busy ? null : onPressed,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    busy
                        ? const SizedBox(
                            width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                          )
                        : Icon(icon, size: 19, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// 12) دوائر الإجراءات السريعة (Quick Action Circle)
// ============================================================
class PremiumActionCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback onTap;
  const PremiumActionCircle({
    super.key,
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.30), width: 1.2),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 7),
          // التسمية: سطر واحد مع اقتطاع آمن وحجم ≥11 للقراءة
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 92),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 13) صف قائمة احترافي موحد (Leader Row) — يعمل في الوضعين
// ============================================================
class PremiumListTile extends StatelessWidget {
  final IconData icon;
  final Color iconTint;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  const PremiumListTile({
    super.key,
    required this.icon,
    this.iconTint = A2Z.primary,
    required this.title,
    this.sub,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = danger ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF87171) : A2Z.destructiveOf(context)) : iconTint;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 19, color: tint),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: danger ? tint : cs.onSurface,
                      ),
                    ),
                    if (sub != null && sub!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub!,
                        style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}
