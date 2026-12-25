// ============================================================
// A2Z Design Language 2.0 — حقول الإدخال
// A2ZTextField: تسمية خارجية + خطأ تحت الحقل + عدّاد + مسح.
// A2ZSearchField: بحث موحد مع مسح وزر فلترة اختياري.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

class A2ZTextField extends StatefulWidget {
  const A2ZTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.errorText,
    this.helperText,
    this.prefixIcon,
    this.suffix,
    this.showClear = false,
    this.keyboardType,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.readOnly = false,
    this.onTap,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.enabled = true,
    this.focusNode,
    this.autofocus = false,
    this.obscureText = false,
    this.inputFormatters,
    this.initialValue,
    this.textCapitalization = TextCapitalization.none,
    this.radius = 12,
    this.isDense = false,
    this.textAlign = TextAlign.start,
    this.prefixText,
    this.suffixText,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? errorText;
  final String? helperText;
  final IconData? prefixIcon;

  /// عنصر إضافي في نهاية الحقل (يُدمج مع زر المسح إن وُجد).
  final Widget? suffix;
  final bool showClear;
  final TextInputType? keyboardType;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final bool readOnly;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool enabled;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool obscureText;
  final List<TextInputFormatter>? inputFormatters;
  final String? initialValue;
  final TextCapitalization textCapitalization;
  final double radius;
  final bool isDense;
  final TextAlign textAlign;
  final String? prefixText;
  final String? suffixText;

  @override
  State<A2ZTextField> createState() => _A2ZTextFieldState();
}

class _A2ZTextFieldState extends State<A2ZTextField> {
  late TextEditingController _controller;
  late bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        TextEditingController(text: widget.initialValue ?? '');
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant A2ZTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;

    _controller.removeListener(_onTextChanged);
    if (_ownsController) _controller.dispose();
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        TextEditingController(text: widget.initialValue ?? '');
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted && widget.showClear) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool hasText = _controller.text.isNotEmpty;

    final List<Widget> suffixWidgets = <Widget>[
      if (widget.suffix != null) widget.suffix!,
      if (widget.showClear && hasText && widget.enabled)
        IconButton(
          tooltip: 'مسح',
          icon: const Icon(Icons.close_rounded, size: 18),
          onPressed: () {
            _controller.clear();
            widget.onChanged?.call('');
            setState(() {});
          },
        ),
    ];

    final Widget? suffixIcon = suffixWidgets.isEmpty
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: suffixWidgets,
          );

    final Widget field = TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      onTap: widget.onTap,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      obscureText: widget.obscureText,
      maxLength: widget.maxLength,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      minLines: widget.obscureText ? null : widget.minLines,
      inputFormatters: widget.inputFormatters,
      textAlign: widget.textAlign,
      onChanged: (String v) {
        if (widget.showClear) setState(() {});
        widget.onChanged?.call(v);
      },
      onSubmitted: widget.onSubmitted,
      style: TextStyle(
        fontSize: 14,
        color: cs.onSurface,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: widget.hint,
        errorText: widget.errorText,
        helperText: widget.helperText,
        prefixIcon: widget.prefixIcon == null
            ? null
            : Icon(widget.prefixIcon, size: 20),
        suffixIcon: suffixIcon,
        prefixText: widget.prefixText,
        suffixText: widget.suffixText,
        isDense: widget.isDense,
        filled: true,
        fillColor: cs.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          borderSide: BorderSide(color: cs.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          borderSide: BorderSide(color: cs.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          borderSide: BorderSide(color: cs.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          borderSide: BorderSide(color: cs.error, width: 1.8),
        ),
        errorMaxLines: 3,
      ),
    );

    if (widget.label == null) return field;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: 6, right: 2, left: 2),
          child: Text(
            widget.label!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        field,
      ],
    );
  }
}

/// حقل بحث موحد (بحث + مسح + فلترة اختيارية).
class A2ZSearchField extends StatefulWidget {
  const A2ZSearchField({
    super.key,
    this.controller,
    this.hint = 'ابحث…',
    this.onChanged,
    this.onSubmitted,
    this.onFilter,
    this.filterTooltip = 'فلترة',
    this.autofocus = false,
    this.enabled = true,
  });

  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onFilter;
  final String filterTooltip;
  final bool autofocus;
  final bool enabled;

  @override
  State<A2ZSearchField> createState() => _A2ZSearchFieldState();
}

class _A2ZSearchFieldState extends State<A2ZSearchField> {
  late TextEditingController _controller;
  late bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_refresh);
  }

  @override
  void didUpdateWidget(covariant A2ZSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;

    _controller.removeListener(_refresh);
    if (_ownsController) _controller.dispose();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool hasText = _controller.text.isNotEmpty;
    return TextField(
      controller: _controller,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      style: TextStyle(fontSize: 14, color: cs.onSurface),
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.search_rounded, size: 21),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (hasText)
              IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _controller.clear();
                  widget.onChanged?.call('');
                  setState(() {});
                },
              ),
            if (widget.onFilter != null)
              IconButton(
                tooltip: widget.filterTooltip,
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: widget.onFilter,
              ),
          ],
        ),
        isDense: true,
        filled: true,
        fillColor: cs.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(A2ZRadius.full),
          borderSide: BorderSide(color: cs.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(A2ZRadius.full),
          borderSide: BorderSide(color: cs.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(A2ZRadius.full),
          borderSide: BorderSide(color: cs.primary, width: 1.8),
        ),
      ),
    );
  }
}
