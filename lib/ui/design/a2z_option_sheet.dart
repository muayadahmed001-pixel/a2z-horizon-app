// ============================================================
// A2Z Design Language 2.0 — ورقة خيارات موحدة (Option Sheet)
// A2ZOptionSheet: تعرض قائمة صفوف قابلة للاختيار مع قيمة/عنوان/شارة/وصف
// ويدعم البحث، الوضع المفرد والمتعدد، RTL، وضع ليلي.
// ============================================================
import 'package:flutter/material.dart';

/// خيار ضمن ورقة الخيارات.
class A2ZOptionSheetOption<T> {
  const A2ZOptionSheetOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.searchable = false,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool searchable;
}

/// Modes for the option sheet.
enum A2ZOptionSheetMode { single, multi }

/// ورقة خيارات — صفوف قابلة للاختيار مع خيار محدّد.
class A2ZOptionSheet<T> extends StatefulWidget {
  const A2ZOptionSheet({
    super.key,
    required this.title,
    required this.options,
    this.subtitle,
    this.icon,
    this.mode = A2ZOptionSheetMode.single,
    this.onChanged,
    this.initialValue,
    this.showSearch = true,
    this.minSearchChars = 2,
    this.searchLabel = 'بحث...',
    this.noResults = 'لا توجد نتائج',
    this.onSearchChanged,
    this.confirmLabel = 'تأكيد',
    this.cancelLabel = 'إلغاء',
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final A2ZOptionSheetMode mode;
  final List<A2ZOptionSheetOption<T>> options;
  final void Function(dynamic)? onChanged;
  final T? initialValue;
  final bool showSearch;
  final int minSearchChars;
  final String searchLabel;
  final String noResults;

  /// اختيار لتغذية حقل البحث (اختياري).
  final void Function(String)? onSearchChanged;
  final String confirmLabel;
  final String cancelLabel;

  @override
  State<A2ZOptionSheet<T>> createState() => _A2ZOptionSheetState<T>();
}

class _A2ZOptionSheetState<T> extends State<A2ZOptionSheet<T>> {
  T? _selected;
  List<T>? _selectedList; // متعدد
  String _search = '';
  late List<A2ZOptionSheetOption<T>> _filtered;

  @override
  void initState() {
    super.initState();
    if (widget.mode == A2ZOptionSheetMode.multi) {
      _selectedList = widget.initialValue is List<T> ? widget.initialValue as List<T> : null;
    } else {
      _selected = widget.initialValue;
    }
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

  void _toggleOption(A2ZOptionSheetOption<T> opt) {
    if (widget.mode == A2ZOptionSheetMode.single) {
      setState(() => _selected = opt.value);
      widget.onChanged?.call(opt.value);
    } else {
      final Set<T> sel = (_selectedList ?? []).toSet();
      if (sel.contains(opt.value)) {
        sel.remove(opt.value);
      } else {
        sel.add(opt.value);
      }
      setState(() => _selectedList = sel.isEmpty ? null : sel.toList());
      widget.onChanged?.call(_selectedList);
    }
  }

  void _confirm() {
    if (widget.mode == A2ZOptionSheetMode.single) {
      widget.onChanged?.call(_selected);
    } else {
      widget.onChanged?.call(_selectedList);
    }
  }

  void _cancel() {
    widget.onChanged?.call(null);
  }

  bool _isSelected(A2ZOptionSheetOption<T> opt) {
    if (widget.mode == A2ZOptionSheetMode.single) {
      return _selected != null && _selected == opt.value;
    }
    final list = _selectedList;
    return list != null && list.contains(opt.value);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    final bool showSearchBox = widget.showSearch;
    final bool searchActive = widget.mode == A2ZOptionSheetMode.single ? true : _search.isNotEmpty;
    final bool showOptions = _filtered.isNotEmpty || searchActive;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // الرأس
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
          child: Row(
            children: [
              if (widget.icon != null) ...[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Icon(widget.icon, size: 20, color: cs.primary),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: cs.onSurface,
                      ),
                    ),
                    if ((widget.subtitle ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle!,
                        style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1),
        // حقل البحث
        if (showSearchBox) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: TextField(
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: widget.searchLabel,
                hintStyle: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
                prefixIcon: Icon(Icons.search_rounded, size: 14, color: cs.onSurfaceVariant),
                filled: true,
                fillColor: cs.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: cs.outline, width: 1),
                ),
              ),
              cursorColor: cs.primary,
            ),
          ),
        ],
        // قائمة الخيارات
        const SizedBox(height: 4),
        if (showOptions) ..._filtered.map((opt) => _buildOptionRow(opt, cs, isDark))
        else if (searchActive)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Text(
              widget.noResults,
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
          ),
        // صف الإجراء
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _cancel,
                  child: Text(widget.cancelLabel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _confirm,
                  child: Text(widget.confirmLabel),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOptionRow(A2ZOptionSheetOption<T> opt, ColorScheme cs, bool isDark) {
    final bool selected = _isSelected(opt);
    final Color textColor = selected ? cs.primary : cs.onSurfaceVariant;
    final Color bgColor = selected ? cs.primary.withValues(alpha: 0.06) : cs.surface;
    final Color borderColor = selected ? cs.primary : cs.outline.withValues(alpha: 0.3);

    return InkWell(
      onTap: opt.enabled ? () => _toggleOption(opt) : null,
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
