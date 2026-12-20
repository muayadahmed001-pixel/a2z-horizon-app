// ============================================================
// A2Z HORIZON — عناصر مشتركة لمسار طرق البيع الست (v16.32)
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/sale_methods.dart';
import '../../core/theme.dart';
import '../../data/models.dart';

/// أيقونة مادية لكل طريقة بيع (بدل الرموز التعبيرية — كأيقونات المرجع)
IconData saleMethodIcon(String id) {
  switch (id) {
    case 'food_cafe':
      return Icons.restaurant_rounded;
    case 'weight_price':
      return Icons.scale_rounded;
    case 'variants_color':
      return Icons.checkroom_rounded;
    case 'meter_price':
      return Icons.straighten_rounded;
    case 'liter_price':
      return Icons.local_drink_rounded;
    default:
      return Icons.inventory_2_rounded;
  }
}

/// صورة مصغرة محايدة لمنتج في مسار طرق البيع (بلا رموز أو إيموجي)
class MethodThumb extends StatelessWidget {
  final Product product;
  final double size;
  const MethodThumb({super.key, required this.product, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final img = p.displayImage.trim();
    final hasImg = img.startsWith('data:') || img.startsWith('http');
    final fallback = Container(
      alignment: Alignment.center,
      color: A2Z.softBgOf(context),
      child: Icon(
        Icons.image_outlined,
        size: size * 0.42,
        color: A2Z.ink3Of(context),
      ),
    );
    Widget child;
    if (!hasImg) {
      child = fallback;
    } else if (img.startsWith('http')) {
      child = Image.network(
        img,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      try {
        child = Image.memory(
          base64Decode(img.split(',').last),
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => fallback,
        );
      } catch (_) {
        child = fallback;
      }
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
        color: A2Z.softBgOf(context),
      ),
      child: child,
    );
  }
}

/// لون مميز لكل طريقة بيع (متوافق مع هوية A2Z)
Color saleMethodColor(String id, BuildContext context) {
  switch (id) {
    case 'food_cafe':
      return const Color(0xFFFF4D00);
    case 'weight_price':
      return A2Z.okOf(context);
    case 'variants_color':
      return A2Z.primaryOf(context);
    case 'meter_price':
      return A2Z.primaryOf(context);
    case 'liter_price':
      return A2Z.infoOf(context);
    default:
      return A2Z.warnOf(context);
  }
}

class MethodBadge extends StatelessWidget {
  final String methodId;
  final bool dense;
  const MethodBadge({super.key, required this.methodId, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final m = saleMethodById(methodId);
    final c = saleMethodColor(m.id, context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(saleMethodIcon(m.id), size: dense ? 11 : 13, color: c),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              m.shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: dense ? 9.5 : 10.5,
                fontWeight: FontWeight.w900,
                color: c,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// صندوق إدخال موحد بهوية A2Z
InputDecoration methodInputDecoration(
  BuildContext context, {
  String? hint,
  String? label,
  Widget? prefixIcon,
  Widget? suffixIcon,
  String? suffixText,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
    labelStyle: TextStyle(
      fontSize: 12.5,
      color: A2Z.ink3Of(context),
      fontWeight: FontWeight.w700,
    ),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    suffixText: suffixText,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    filled: true,
    fillColor: A2Z.softBgOf(context),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: A2Z.lineOf(context)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: A2Z.primary, width: 1.6),
    ),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  );
}

/// بطاقة قسم بيضاء بزوايا ناعمة
class FlowCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  const FlowCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: child,
    );
  }
}

/// شريحة اختيار (Chip) موحدة
class FlowChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;
  final Widget? leading;
  const FlowChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.color,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? A2Z.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c : A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? c : A2Z.lineOf(context),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 5)],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: selected
                    ? (c.computeLuminance() > 0.40
                          ? Colors.black
                          : Colors.white)
                    : A2Z.inkOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// محرر إعدادات الطريقة في الخطوة (١) وورقة التعديل — يعدّل [info] مباشرة
/// ويستدعي [onChanged] بعد كل تغيير. عند تغيير الطريقة يجب تغيير الـ key.
class MethodSetupFields extends StatefulWidget {
  final ProductMethodInfo info;
  final VoidCallback onChanged;
  const MethodSetupFields({
    super.key,
    required this.info,
    required this.onChanged,
  });

  @override
  State<MethodSetupFields> createState() => _MethodSetupFieldsState();
}

class _MethodSetupFieldsState extends State<MethodSetupFields> {
  late final TextEditingController _minAmountCtrl;
  late final TextEditingController _minGramsCtrl;
  final _axisAddCtrl = TextEditingController();
  final _customColorCtrl = TextEditingController();
  final _customUnitCtrl = TextEditingController();
  final _customPrepCtrl = TextEditingController();
  final _customAddonCtrl = TextEditingController();

  ProductMethodInfo get info => widget.info;

  @override
  void initState() {
    super.initState();
    _minAmountCtrl = TextEditingController(
      text: info.minAmount > 0 ? Money.fmt(info.minAmount) : '',
    );
    _minGramsCtrl = TextEditingController(
      text: info.minGrams > 0 ? '${info.minGrams}' : '',
    );
  }

  @override
  void dispose() {
    _minAmountCtrl.dispose();
    _minGramsCtrl.dispose();
    _axisAddCtrl.dispose();
    _customColorCtrl.dispose();
    _customUnitCtrl.dispose();
    _customPrepCtrl.dispose();
    _customAddonCtrl.dispose();
    super.dispose();
  }

  void _notify() {
    setState(() {});
    widget.onChanged();
  }

  String _newId(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch % 1000000}';

  @override
  Widget build(BuildContext context) {
    final m = info.method;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (m.isFood) ..._buildFood(context),
        if (m.isWeight) ..._buildWeight(context),
        if (m.isVariants) ..._buildVariants(context),
        if ((m.isMeasured && !m.isWeight) || m.isUnitMulti)
          ..._buildMeasured(context),
        if (m.isMeasured &&
            (m.prepOptions.isNotEmpty || (m.prepLabel ?? '').isNotEmpty))
          ..._buildPrep(context),
      ],
    );
  }

  // ---------- مطاعم وكافيهات: الأحجام والوجبات + الإضافات (أسماء فقط، الأسعار في ٣) ----------
  List<Widget> _buildFood(BuildContext context) {
    return [
      _miniTitle(context, 'أصناف/أحجام الوجبة (تسعّرها في الخطوة ٣)'),
      for (var i = 0; i < info.mealOptions.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: ValueKey('meal_${info.mealOptions[i].id}'),
                  initialValue: info.mealOptions[i].name,
                  style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
                  decoration: methodInputDecoration(
                    context,
                    hint: 'اسم الحجم (عادي/وسط/كبير)',
                    prefixIcon: const Icon(
                      Icons.restaurant_menu_rounded,
                      size: 18,
                    ),
                  ),
                  onChanged: (v) {
                    info.mealOptions[i].name = v.trim();
                    widget.onChanged();
                  },
                ),
              ),
              IconButton(
                tooltip: 'حذف',
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: A2Z.destructiveOf(context),
                ),
                onPressed: info.mealOptions.length <= 1
                    ? null
                    : () {
                        info.mealOptions.removeAt(i);
                        _notify();
                      },
              ),
            ],
          ),
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () {
            info.mealOptions.add(
              MethodOption(id: _newId('m'), name: '', price: 0),
            );
            _notify();
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text(
            'إضافة حجم/صنف',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),
      ),
      const SizedBox(height: 6),
      _miniTitle(context, 'الإضافات (اختيارية — فعّل سعرها في الخطوة ٣)'),
      for (var i = 0; i < info.addons.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: ValueKey('addon_${info.addons[i].id}'),
                  initialValue: info.addons[i].name,
                  style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
                  decoration: methodInputDecoration(
                    context,
                    hint: 'إضافة (جبنة/بطاطس/مشروب)',
                    prefixIcon: const Icon(
                      Icons.add_circle_outline_rounded,
                      size: 18,
                    ),
                  ),
                  onChanged: (v) {
                    info.addons[i].name = v.trim();
                    widget.onChanged();
                  },
                ),
              ),
              IconButton(
                tooltip: 'حذف',
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: A2Z.destructiveOf(context),
                ),
                onPressed: () {
                  info.addons.removeAt(i);
                  _notify();
                },
              ),
            ],
          ),
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () {
            info.addons.add(
              MethodOption(id: _newId('a'), name: '', price: 0, enabled: false),
            );
            _notify();
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text(
            'إضافة إضافة',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    ];
  }

  // ---------- بالكيلو أو السعر ----------
  List<Widget> _buildWeight(BuildContext context) {
    return [
      _miniTitle(context, 'طريقة البيع للزبون'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          FlowChoiceChip(
            label: 'بالوزن فقط',
            selected: info.sellMode == 'unit',
            onTap: () {
              info.sellMode = 'unit';
              _notify();
            },
            color: saleMethodColor(info.method.id, context),
          ),
          FlowChoiceChip(
            label: 'بالمبلغ فقط',
            selected: info.sellMode == 'amount',
            onTap: () {
              info.sellMode = 'amount';
              _notify();
            },
            color: saleMethodColor(info.method.id, context),
          ),
          FlowChoiceChip(
            label: 'بالوزن أو بالمبلغ',
            selected: info.sellMode == 'both',
            onTap: () {
              info.sellMode = 'both';
              _notify();
            },
            color: saleMethodColor(info.method.id, context),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _miniTitle(context, 'الحد الأدنى للبيع'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          FlowChoiceChip(
            label: 'بالمبلغ (ر.ي)',
            selected: info.minMode == 'amount',
            onTap: () {
              info.minMode = 'amount';
              _notify();
            },
            color: saleMethodColor(info.method.id, context),
          ),
          FlowChoiceChip(
            label: 'بالوزن (جرام)',
            selected: info.minMode == 'grams',
            onTap: () {
              info.minMode = 'grams';
              _notify();
            },
            color: saleMethodColor(info.method.id, context),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (info.minMode == 'amount') ...[
        TextFormField(
          controller: _minAmountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
          decoration: methodInputDecoration(
            context,
            label: 'أقل مبلغ للبيع (ر.ي)',
            hint: 'مثال: 1000',
            suffixText: 'ر.ي',
          ),
          onChanged: (v) {
            final parsed = Money.parseCur(v);
            info.minAmount = parsed < 0 ? 0 : parsed;
            widget.onChanged();
            setState(() {});
          },
        ),
        const SizedBox(height: 6),
        Text(
          info.minAmount > 0
              ? 'لن يتمكن الزبون من الشراء بأقل من هذا المبلغ — يُحوَّل تلقائياً إلى وزن في الخطوة ٣'
              : 'بدون حد أدنى',
          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
        ),
      ] else ...[
        TextFormField(
          controller: _minGramsCtrl,
          keyboardType: TextInputType.number,
          style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
          decoration: methodInputDecoration(
            context,
            label: 'أقل وزن للبيع (جرام)',
            hint: 'مثال: 250',
            suffixText: 'جم',
          ),
          onChanged: (v) {
            info.minGrams = int.tryParse(v.trim()) ?? 0;
            widget.onChanged();
            setState(() {});
          },
        ),
        const SizedBox(height: 6),
        Text(
          'الحد الأدنى بالوزن — يُحوَّل تلقائياً إلى مبلغ عند التسعير',
          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
        ),
      ],
      const SizedBox(height: 10),
      _miniTitle(context, 'وحدات البيع المعروضة (اختر ما يظهر للزبون)'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final u in info.multiUnits)
            FlowChoiceChip(
              label: u.name,
              selected: u.enabled,
              color: saleMethodColor(info.method.id, context),
              onTap: () {
                u.enabled = !u.enabled;
                _notify();
              },
            ),
        ],
      ),
    ];
  }

  // ---------- مقاسات وألوان ----------
  List<Widget> _buildVariants(BuildContext context) {
    final color = saleMethodColor(info.method.id, context);
    return [
      _miniTitle(context, 'قوالب جاهزة للمقاسات'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final p in kVariantPresets)
            FlowChoiceChip(
              label: p.label,
              selected: _sameList(info.axis1, p.options),
              color: color,
              onTap: () {
                info.axis1 = List<String>.from(p.options);
                info.axis1Name = p.id == 'storage' ? 'السعة' : 'المقاس';
                _notify();
              },
            ),
        ],
      ),
      const SizedBox(height: 10),
      _miniTitle(context, '${info.axis1Name} (المحور الأول — مقاس/موديل/سعة)'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final a in info.axis1)
            InputChip(
              label: Text(
                a,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onDeleted: () {
                info.axis1.remove(a);
                _notify();
              },
              backgroundColor: color.withValues(alpha: 0.08),
              side: BorderSide(color: color.withValues(alpha: 0.3)),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _axisAddCtrl,
              style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
              decoration: methodInputDecoration(
                context,
                hint: 'أضف ${info.axis1Name} (مثال: L أو 128GB)',
              ),
              onSubmitted: (_) => _addAxis(),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: _addAxis,
            style: FilledButton.styleFrom(
              backgroundColor: color,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            child: const Text(
              'إضافة',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _miniTitle(context, '${info.axis2Name} (المحور الثاني — اختر الألوان)'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final c in kSaleColors)
            _ColorPickChip(
              name: c.name,
              hex: info.colorHex[c.name] ?? c.hex,
              selected: info.axis2.contains(c.name),
              onTap: () {
                if (info.axis2.contains(c.name)) {
                  info.axis2.remove(c.name);
                } else {
                  info.axis2.add(c.name);
                }
                _notify();
              },
            ),
          for (final c in info.axis2.where(
            (e) => !kSaleColors.any((k) => k.name == e),
          ))
            InputChip(
              label: Text(
                c,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onDeleted: () {
                info.axis2.remove(c);
                _notify();
              },
              backgroundColor: color.withValues(alpha: 0.08),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _customColorCtrl,
              style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
              decoration: methodInputDecoration(
                context,
                hint: 'لون آخر (مثال: كحلي)',
              ),
              onSubmitted: (_) => _addCustomColor(),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: _addCustomColor,
            style: FilledButton.styleFrom(
              backgroundColor: color,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            child: const Text(
              'إضافة',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'سيُنشأ تشكيلة لكل تركيبة (${info.axis1.length} × ${info.axis2.length}) وتُدخل كمياتها وأسعارها في (٢) و(٣).',
        style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
      ),
    ];
  }

  void _addAxis() {
    final v = _axisAddCtrl.text.trim();
    if (v.isEmpty) return;
    if (!info.axis1.contains(v)) info.axis1.add(v);
    _axisAddCtrl.clear();
    _notify();
  }

  void _addCustomColor() {
    final v = _customColorCtrl.text.trim();
    if (v.isEmpty) return;
    if (!info.axis2.contains(v)) info.axis2.add(v);
    info.colorHex.putIfAbsent(v, () => '#64748B');
    _customColorCtrl.clear();
    _notify();
  }

  bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ---------- بالمتر/باللتر/بالقطعة: وحدات البيع ----------
  List<Widget> _buildMeasured(BuildContext context) {
    final color = saleMethodColor(info.method.id, context);
    return [
      _miniTitle(
        context,
        'وحدات البيع (اختر ما يظهر للزبون — السعر لكل وحدة في الخطوة ٣)',
      ),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final u in info.multiUnits)
            FlowChoiceChip(
              label: u.name,
              selected: u.enabled,
              color: color,
              onTap: () {
                u.enabled = !u.enabled;
                _notify();
              },
            ),
        ],
      ),
      if (info.method.isUnitMulti) ...[
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customUnitCtrl,
                decoration: methodInputDecoration(
                  context,
                  hint: 'أضف وحدة خاصة (مثال: قلص صغير)',
                ),
                onSubmitted: (_) => _addCustomUnit(),
              ),
            ),
            const SizedBox(width: 6),
            FilledButton.tonal(
              onPressed: _addCustomUnit,
              child: const Text('إضافة وحدة'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _miniTitle(context, 'إضافات اختيارية (يُحدد سعرها في الخطوة ٣)'),
        if (info.addons.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final addon in info.addons)
                InputChip(
                  label: Text(addon.name),
                  onDeleted: () {
                    info.addons.remove(addon);
                    _notify();
                  },
                ),
            ],
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customAddonCtrl,
                decoration: methodInputDecoration(
                  context,
                  hint: 'مثال: ثلج / سكر / نكهة / تغليف',
                ),
                onSubmitted: (_) => _addCustomAddon(),
              ),
            ),
            const SizedBox(width: 6),
            FilledButton.tonal(
              onPressed: _addCustomAddon,
              child: const Text('إضافة'),
            ),
          ],
        ),
      ],
      if (info.method.isMeasured && !info.method.isWeight) ...[
        if (info.method.calcType == 'meter') ...[
          const SizedBox(height: 10),
          _miniTitle(context, 'نمط القياس (للأطوال والمقاسات)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FlowChoiceChip(
                label: 'طولي (متر)',
                selected: info.dimensionMode == 'linear',
                color: color,
                onTap: () {
                  info.dimensionMode = 'linear';
                  _notify();
                },
              ),
              FlowChoiceChip(
                label: 'طول × عرض',
                selected: info.dimensionMode == 'area',
                color: color,
                onTap: () {
                  info.dimensionMode = 'area';
                  _notify();
                },
              ),
              FlowChoiceChip(
                label: 'طول × عرض × ارتفاع',
                selected: info.dimensionMode == 'volume',
                color: color,
                onTap: () {
                  info.dimensionMode = 'volume';
                  _notify();
                },
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        _miniTitle(context, 'طريقة البيع للزبون'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FlowChoiceChip(
              label: 'بالوحدة',
              selected: info.sellMode == 'unit',
              onTap: () {
                info.sellMode = 'unit';
                _notify();
              },
              color: color,
            ),
            FlowChoiceChip(
              label: 'بالمبلغ',
              selected: info.sellMode == 'amount',
              onTap: () {
                info.sellMode = 'amount';
                _notify();
              },
              color: color,
            ),
            FlowChoiceChip(
              label: 'بالوحدة أو بالمبلغ',
              selected: info.sellMode == 'both',
              onTap: () {
                info.sellMode = 'both';
                _notify();
              },
              color: color,
            ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _buildPrep(BuildContext context) {
    final label = info.method.prepLabel ?? 'خيارات التجهيز (اختياري)';
    return [
      const SizedBox(height: 10),
      _miniTitle(context, label),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final p in info.method.prepOptions)
            FlowChoiceChip(
              label: p,
              selected: info.prepOptions.contains(p),
              color: saleMethodColor(info.method.id, context),
              onTap: () {
                if (info.prepOptions.contains(p)) {
                  info.prepOptions.remove(p);
                } else {
                  info.prepOptions.add(p);
                }
                _notify();
              },
            ),
          for (final p in info.prepOptions.where(
            (value) => !info.method.prepOptions.contains(value),
          ))
            InputChip(
              label: Text(p),
              onDeleted: () {
                info.prepOptions.remove(p);
                _notify();
              },
            ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _customPrepCtrl,
              decoration: methodInputDecoration(
                context,
                hint: 'أضف خيار تجهيز خاص',
              ),
              onSubmitted: (_) => _addCustomPrep(),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton.tonal(
            onPressed: _addCustomPrep,
            child: const Text('إضافة'),
          ),
        ],
      ),
    ];
  }

  void _addCustomUnit() {
    final value = _customUnitCtrl.text.trim();
    if (value.isEmpty ||
        info.multiUnits.any(
          (unit) => unit.name.toLowerCase() == value.toLowerCase(),
        )) {
      return;
    }
    info.multiUnits.add(MethodUnit(name: value, enabled: true));
    _customUnitCtrl.clear();
    _notify();
  }

  void _addCustomPrep() {
    final value = _customPrepCtrl.text.trim();
    if (value.isEmpty ||
        info.prepOptions.any(
          (option) => option.toLowerCase() == value.toLowerCase(),
        )) {
      return;
    }
    info.prepOptions.add(value);
    _customPrepCtrl.clear();
    _notify();
  }

  void _addCustomAddon() {
    final value = _customAddonCtrl.text.trim();
    if (value.isEmpty ||
        info.addons.any(
          (option) => option.name.toLowerCase() == value.toLowerCase(),
        )) {
      return;
    }
    info.addons.add(
      MethodOption(id: _newId('a'), name: value, price: 0, enabled: true),
    );
    _customAddonCtrl.clear();
    _notify();
  }

  Widget _miniTitle(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      t,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
        color: A2Z.inkOf(context),
      ),
    ),
  );
}

class _ColorPickChip extends StatelessWidget {
  final String name;
  final String hex;
  final bool selected;
  final VoidCallback onTap;
  const _ColorPickChip({
    required this.name,
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  Color _parse(String h, BuildContext context) {
    final s = h.replaceAll('#', '');
    final v = int.tryParse(s.length == 6 ? 'FF$s' : s, radix: 16);
    return v == null ? A2Z.inkSoftOf(context) : Color(v);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? A2Z.primary.withValues(alpha: 0.10)
              : A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? A2Z.primary : A2Z.lineOf(context),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: _parse(hex, context),
                shape: BoxShape.circle,
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 11,
                      color: _parse(hex, context).computeLuminance() > 0.40
                          ? Colors.black
                          : Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: 5),
            Text(
              name,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: A2Z.inkOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
