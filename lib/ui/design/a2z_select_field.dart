// ============================================================
// A2Z Design Language 2.0 — حقل الاختيار الموحد (Select Field)
// A2ZSelectField: يعرض خياراً محدّداً مع سهم، ويفتح قائمة خيارات
// متاحة بالسطر نفسه (مع بحث عند enabled).
// يدعم الوضع المفرد والمتعدد، RTL، وضع ليلي، ولمس ≥48px.
// ============================================================
import 'package:flutter/material.dart';

/// خيار ضمن حقل الاختيار الموحد.
class A2ZSelectOption<T> {
  const A2ZSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTap,
    this.enabled = true,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
}

/// Modes for the select field.
enum A2ZSelectMode { single, multi }

/// حقل اختيار موحد — يعرض الخيار المحدّد وخيارات الاختيار المتاحة.
class A2ZSelectField<T> extends StatefulWidget {
  const A2ZSelectField({
    super.key,
    required this.label,
    this.hint,
    required this.options,
    this.mode = A2ZSelectMode.single,
    this.onChanged,
    this.initialValue,
    this.showSearch = true,
    this.minSearchChars = 2,
    this.searchLabel = 'بحث...',
    this.noResults = 'لا توجد نتائج',
    this.onSearchChanged,
  });

  final String label;
  final String? hint;
  final List<A2ZSelectOption<T>> options;
  final A2ZSelectMode mode;
  final ValueChanged<T?>? onChanged;
  final T? initialValue;
  final bool showSearch;
  final int minSearchChars;
  final String searchLabel;
  final String noResults;

  /// اختيار لتغذية حقل البحث (إذا أُضيف لاحقاً).
  final void Function(String)? onSearchChanged;

  @override
  State<A2ZSelectField<T>> createState() => _A2ZSelectFieldState<T>();
}

class _A2ZSelectFieldState<T> extends State<A2ZSelectField<T>> {
  T? _selected;
  String _search = '';
  late List<A2ZSelectOption<T>> _filtered;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialValue;
    _filtered = widget.options;
  }

  void _onSearchChanged(String val) {
    setState(() => _search = val);
    widget.onSearchChanged?.call(val);
    final q = val.trim().toLowerCase();
    if (q.isEmpty || val.trim().length < widget.minSearchChars) {
      _filtered = widget.options;
    } else {
      _filtered = widget.options.where((opt) {
        final label = opt.label.toLowerCase();
        final sub = opt.subtitle?.toLowerCase() ?? '';
        return label.contains(q) || sub.contains(q);
      }).toList();
    }
  }

  void _selectOption(A2ZSelectOption<T> opt) {
    setState(() => _selected = opt.value);
    widget.onChanged?.call(opt.value);
    opt.onTap?.call();
  }

  A2ZSelectOption<T>? _findOptionByValue(T? value) {
    for (final opt in widget.options) {
      if (opt.value == value) return opt;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    // الخيار المعروض حاليًا
    A2ZSelectOption<T>? match;
    if (_selected != null) {
      match = _findOptionByValue(_selected);
    }
    final String displayValue = match?.label ?? widget.hint ?? '—';

    // حقل البحث: الوضع المفرد مع إظهار بحث دائم؛ الوضع المتعدد مع البحث عند كتابة
    final bool showSearchBox = widget.mode == A2ZSelectMode.single && widget.showSearch;
    final bool searchActive = widget.mode == A2ZSelectMode.multi && _search.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // السطر: التسمية + القيمة الحالية + السهم
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? cs.primary.withValues(alpha: 0.08) : cs.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark ? cs.primary.withValues(alpha: 0.3) : cs.outline,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayValue,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down_rounded, size: 18, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ],
          ),
        ),
        // حقل البحث
        if ((showSearchBox || searchActive) && widget.options.length > 1) ...[
          const SizedBox(height: 4),
          TextField(
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: widget.searchLabel,
              hintStyle: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
              prefixIcon: Icon(Icons.search_rounded, size: 14, color: cs.onSurfaceVariant),
              filled: true,
              fillColor: cs.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: cs.outline, width: 1),
              ),
            ),
            cursorColor: cs.primary,
          ),
        ],
        // قائمة الخيارات (مفلّتة حسب الوضع)
        if (_filtered.isNotEmpty || searchActive) ...[
          const SizedBox(height: 4),
          ..._filtered.map((opt) => _buildOptionRow(opt, cs, isDark)),
        ] else if (searchActive) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.noResults,
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOptionRow(A2ZSelectOption<T> opt, ColorScheme cs, bool isDark) {
    final bool selected = _selected != null && _selected == opt.value;
    final Color textColor = selected ? cs.primary : cs.onSurfaceVariant;
    final Color bgColor = selected ? cs.primary.withValues(alpha: 0.06) : cs.surface;
    final Color borderColor = selected ? cs.primary : cs.outline.withValues(alpha: 0.3);

    return InkWell(
      onTap: opt.enabled ? () => _selectOption(opt) : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            if (opt.icon != null) ...[
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? cs.primary.withValues(alpha: 0.12) : cs.surface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(opt.icon, size: 14, color: selected ? cs.primary : cs.onSurfaceVariant),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    opt.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  if (opt.subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      opt.subtitle!,
                      style: TextStyle(fontSize: 9.5, color: cs.onSurfaceVariant, height: 1.2),
                    ),
                  ],
                ],
              ),
            ),
            if (opt.trailing != null) ...[
              const SizedBox(width: 6),
              opt.trailing!,
            ] else if (selected) ...[
              const SizedBox(width: 18),
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
