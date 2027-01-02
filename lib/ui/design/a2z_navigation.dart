// ============================================================
// A2Z Design Language 2.0 — التنقل
// A2ZFilterTabs: تبويبات فلترة أفقية قابلة للتمرير.
// A2ZBottomBar: شريط تنقل سفلي مخصص (3–5 عناصر) بمؤشر متحرك وشارات.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import 'a2z_chip.dart';

/// عنصر تبويب فلترة.
class A2ZFilterTab {
  const A2ZFilterTab(this.label, {this.icon, this.count});
  final String label;
  final IconData? icon;
  final int? count;
}

/// تبويبات فلترة أفقية — الاختيار يُبرز بحدّ الهوية (Hairline) لا بالتعبئة.
class A2ZFilterTabs extends StatelessWidget {
  const A2ZFilterTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: A2ZSpace.lg),
  });

  final List<A2ZFilterTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          children: <Widget>[
            for (int i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: A2ZSpace.sm),
              A2ZChip(
                label: tabs[i].label,
                icon: tabs[i].icon,
                count: tabs[i].count,
                kind: A2ZChipKind.filter,
                selected: i == selectedIndex,
                onTap: () {
                  if (i != selectedIndex) {
                    try {
                      HapticFeedback.selectionClick();
                    } catch (_) {}
                    onChanged(i);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// عنصر في شريط التنقل السفلي.
class A2ZNavItem {
  const A2ZNavItem({
    required this.icon,
    required this.label,
    IconData? activeIcon,
    this.badge = 0,
  }) : activeIcon = activeIcon ?? icon;

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
}

/// شريط تنقل سفلي موحد (3–5 عناصر) بهوية A2Z، مؤشر متحرك وشارات.
class A2ZBottomBar extends StatelessWidget {
  const A2ZBottomBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.height = 68,
    this.showIndicator = true,
  }) : assert(items.length > 0);

  final List<A2ZNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// ارتفاع الشريط 64–72 (لا يشمل المنطقة الآمنة).
  final double height;
  final bool showIndicator;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final int index = currentIndex < 0
        ? 0
        : (currentIndex >= items.length ? items.length - 1 : currentIndex);
    final double h = height < 64 ? 64 : (height > 72 ? 72 : height);
    final Duration dur = A2ZMotion.durationOf(context, A2ZMotion.slow);

    return Material(
      color: cs.surface,
      child: SafeArea(
        top: false,
        child: Container(
          height: h,
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(
              top: BorderSide(color: cs.outline.withValues(alpha: 0.7)),
            ),
            boxShadow: <BoxShadow>[
              for (final BoxShadow s in t.shadowRaised)
                BoxShadow(
                  color: s.color,
                  blurRadius: s.blurRadius,
                  offset: Offset(0, -s.offset.dy),
                ),
            ],
          ),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double maxW = constraints.maxWidth;
              final int count = items.isEmpty ? 1 : items.length;
              final double itemW = maxW / count;
              final double indicatorW = itemW * 0.56;
              // المؤشر يتحرك بتحويل (إزاحة نسبية) لا بموضع/حجم مُحرَّك:
              // إزاحة مركز الخانة المحددة نسبةً إلى مركز الشريط، معكوسة في RTL.
              final double slotCenter = (index + 0.5) / count;
              final double dx = rtl ? 0.5 - slotCenter : slotCenter - 0.5;

              return Stack(
                children: <Widget>[
                  if (showIndicator)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedSlide(
                          offset: Offset(dx, 0),
                          duration: dur,
                          curve: A2ZMotion.curveOf(context),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: SizedBox(
                                width: indicatorW,
                                height: 36,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: cs.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(A2ZRadius.full),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: Row(
                      children: <Widget>[
                        for (int i = 0; i < items.length; i++)
                          Expanded(
                            child: _A2ZNavButton(
                              item: items[i],
                              selected: showIndicator && i == index,
                              onTap: () {
                                if (i == index && showIndicator) return;
                                try {
                                  HapticFeedback.selectionClick();
                                } catch (_) {}
                                onTap(i);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _A2ZNavButton extends StatelessWidget {
  const _A2ZNavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final A2ZNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color fg = selected ? cs.primary : cs.onSurfaceVariant;
    final Duration dur = A2ZMotion.durationOf(context, A2ZMotion.fast);

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(A2ZRadius.md),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: selected ? 1.08 : 1.0,
                duration: dur,
                curve: A2ZMotion.curveOf(context),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Icon(
                      selected ? item.activeIcon : item.icon,
                      size: 24,
                      color: fg,
                    ),
                    if (item.badge > 0)
                      PositionedDirectional(
                        top: -6,
                        start: -12,
                        child: A2ZBadge(count: item.badge),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
