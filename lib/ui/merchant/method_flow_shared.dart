// ============================================================
// A2Z HORIZON — عناصر مشتركة لمسار طرق البيع الست (v16.32)
// ============================================================

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/sale_methods.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../common/media_helpers.dart';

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
    // v16.40 (بلاغ العميل «المنتجات تظهر بدون صور»): كان المصغر يعرض أيقونة
    // محايدة لأي منتج لا تحمل صورة ملتقطة، بينما شبكة السوق تعرض للمنتجات
    // نفسها صوراً من أصولها (خريطة الاسم←الأصل في MediaHelpers) — فاختلف العرض
    // بين الواجهتين. الآن المصغر يمر بخط الأنابيب نفسه: الصورة الملتقطة ←
    // رابط الشبكة ← أصل المنتج المحلي ← أيقونة القسم، بنفس أولويات السوق.
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
        color: A2Z.softBgOf(context),
      ),
      child: ProductMediaImage(
        category: p.category,
        name: p.name,
        size: size,
        borderRadius: 12,
        fit: BoxFit.cover,
        dataImage: hasImg ? img : null,
      ),
    );
  }
}

/// لون مميز لكل طريقة بيع (متوافق مع هوية A2Z)
/// دورة 21 (مواصفة التوحيد #1): food_cafe كان برتقالي دخيل FF4D00 — صار الذهب الداكن
/// للهوية (AA771C) نفس المستخدم في ثوابت k123 بدل الكهرماني الدخيل.
Color saleMethodColor(String id, BuildContext context) {
  switch (id) {
    case 'food_cafe':
      return A2Z.goldDark;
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
                fontWeight: FontWeight.w600,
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
                fontWeight: FontWeight.w600,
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
  // دورة 25 (ملاحظة العميل ٢٠٢٦/١٢/٢١): الحجم الحالي للمنتج — «الحجم كبير
  // صغير وسط» — يظهر للمنتجات العامة بجوار وحدة البيع، ويُمرَّر للشاشة الأم
  // لتُحفظ مع اسم المنتج (sizeName) كما في نموذج التاجر الكامل.
  final String currentSizeName;
  final ValueChanged<String>? onSizeName;
  /// v3: رمز «طبق بسعر ثابت» — وحدة وجبة واحدة بلا إضافة وحدات
  final bool fixedSingleOption;
  const MethodSetupFields({
    super.key,
    required this.info,
    required this.onChanged,
    this.currentSizeName = '',
    this.onSizeName,
    this.fixedSingleOption = false,
  });

  @override
  State<MethodSetupFields> createState() => _MethodSetupFieldsState();
}

class _MethodSetupFieldsState extends State<MethodSetupFields> {
  late final TextEditingController _minAmountCtrl;
  late final TextEditingController _minGramsCtrl;
  final _axisAddCtrl = TextEditingController();
  final _customColorCtrl = TextEditingController();
  final _customPrepCtrl = TextEditingController();
  final _customAddonCtrl = TextEditingController();
  // دورة 25: وحدات/أحجام مخصصة أضافها التاجر في هذه الجلسة — تظهر في القوائم
  // المنسدلة لبقية منتجات الجلسة نفسها.
  static final List<String> _sessionCustomSaleUnits = [];
  static final List<String> _sessionCustomSizes = ['١ لتر', '٦٠٠ مللي', '٦٠٠ ملي'];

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

  // ---------- مطاعم وكافيهات: v3 — وحدات الوجبة بأسعارها وخصم المخزون ----------
  List<Widget> _buildFood(BuildContext context) {
    return [
      _miniTitle(
        context,
        widget.fixedSingleOption
            ? 'السعر الثابت للطبق'
            : 'وحدات الوجبة وأسعارها (تُحفظ مسعّرة فوراً)',
      ),
      for (var i = 0; i < info.mealOptions.length; i++)
        _mealOptionRow(context, i),
      if (!widget.fixedSingleOption)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () {
              info.mealOptions.add(
                MethodOption(
                  id: _newId('m'),
                  name: '',
                  price: 0,
                  enabled: true,
                  stockFactor: 1,
                ),
              );
              _notify();
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text(
              '＋ إضافة وحدة بيع',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      const SizedBox(height: 6),
      _miniTitle(context, 'الإضافات والتوابع (اختياري — بسعرها)'),
      for (var i = 0; i < info.addons.length; i++) _addonRow(context, i),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _customAddonCtrl,
              decoration: methodInputDecoration(
                context,
                hint: 'أضف إضافة اختيارية (مثال: صوص / جبن / تغليف)',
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
    ];
  }

  /// صف وحدة وجبة v3: تمكين + اسم + السعر (ر.ي) + خصم المخزون
  Widget _mealOptionRow(BuildContext context, int i) {
    final o = info.mealOptions[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    value: o.enabled,
                    onChanged: (v) {
                      o.enabled = v == true;
                      _notify();
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('meal_${o.id}'),
                    initialValue: o.name,
                    style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
                    decoration: methodInputDecoration(
                      context,
                      hint: 'اسم الوحدة (ربع/نص/نفر/وسط…)',
                    ),
                    onChanged: (v) {
                      o.name = v.trim();
                      widget.onChanged();
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'حذف الوحدة',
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
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('meal_price_${o.id}'),
                    initialValue: o.price > 0 ? Money.fmt(o.price) : '',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
                    decoration: methodInputDecoration(
                      context,
                      label: 'السعر (ر.ي)',
                      suffixText: 'ر.ي',
                    ),
                    onChanged: (v) {
                      final parsed = Money.parseCur(v);
                      o.price = parsed < 0 ? 0 : parsed;
                      widget.onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('meal_factor_${o.id}'),
                    initialValue: o.stockFactor == o.stockFactor.roundToDouble()
                        ? '${o.stockFactor.round()}'
                        : '${o.stockFactor}',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
                    decoration: methodInputDecoration(
                      context,
                      label: 'خصم المخزون',
                      suffixText: 'وحدة',
                    ),
                    onChanged: (v) {
                      final d = double.tryParse(v.trim());
                      o.stockFactor = (d == null || d <= 0) ? 1 : d;
                      widget.onChanged();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// صف إضافة وجبة v3: الاسم + السعر + حذف
  Widget _addonRow(BuildContext context, int i) {
    final a = info.addons[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: TextFormField(
              key: ValueKey('addon_${a.id}'),
              initialValue: a.name,
              style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
              decoration: methodInputDecoration(
                context,
                hint: 'إضافة (جبنة/بطاطس/صوص…)',
              ),
              onChanged: (v) {
                a.name = v.trim();
                widget.onChanged();
              },
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 96,
            child: TextFormField(
              key: ValueKey('addon_price_${a.id}'),
              initialValue: a.price > 0 ? Money.fmt(a.price) : '',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
              decoration: methodInputDecoration(
                context,
                label: 'السعر',
                suffixText: 'ر.ي',
              ),
              onChanged: (v) {
                final parsed = Money.parseCur(v);
                a.price = parsed < 0 ? 0 : parsed;
                widget.onChanged();
              },
            ),
          ),
          IconButton(
            tooltip: 'حذف الإضافة',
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
    );
  }

  // ---------- بالكيلو أو السعر ----------
  List<Widget> _buildWeight(BuildContext context) {
    final color = saleMethodColor(info.method.id, context);
    return [
      _sellModeDropdown(context, color),
      const SizedBox(height: 10),
      // v16.47.3 (ملاحظة العميل ٣٠/١٢/٢٠٢٦): الحقول تتبع «طريقة البيع
      // للزبون» مباشرة — بالمبلغ فقط: حقل مبلغ · بالوزن فقط: حقل جرام ·
      // الاثنان معاً: الحقلان معاً. زالت قائمة «الحد الأدنى للبيع» المنسدلة
      // الثانية (كانت تكرر الاختيار بلا معنى).
      if (info.sellMode == 'unit')
        _minGramsField(context)
      else if (info.sellMode == 'amount')
        _minAmountField(context)
      else ...[
        _minAmountField(context),
        const SizedBox(height: 8),
        _minGramsField(context),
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
    final currentPreset = _currentVariantPresetId();
    return [
      // دورة 25 (مواصفة التوحيد): قالب المقاسات كان صف شرائح — قائمة منسدلة.
      DropdownButtonFormField<String>(
        key: ValueKey('variant-preset-$currentPreset'),
        initialValue: currentPreset,
        isExpanded: true,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: 'قالب جاهز للمقاسات',
          hintText: 'اختر قالباً أو أدخل المقاسات يدوياً',
          prefixIcon: Icon(Icons.checkroom_rounded, size: 18, color: color),
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        items: [
          const DropdownMenuItem(
            value: '',
            child: Text('يدوي — أدخل المقاسات بنفسي'),
          ),
          for (final p in kVariantPresets)
            DropdownMenuItem(
              value: p.id,
              child: Text(p.label),
            ),
        ],
        onChanged: (v) {
          if (v == null || v.isEmpty) return;
          final preset = kVariantPresets.firstWhere((p) => p.id == v);
          info.axis1 = List<String>.from(preset.options);
          info.axis1Name = preset.id == 'storage' ? 'السعة' : 'المقاس';
          _notify();
        },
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
                  fontWeight: FontWeight.w600,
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
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
                  fontWeight: FontWeight.w600,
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
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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

  /// id القالب المطابق للمقاسات الحالية ('' = يدوي/لا مطابقة)
  String _currentVariantPresetId() {
    for (final p in kVariantPresets) {
      if (_sameList(info.axis1, p.options)) return p.id;
    }
    return '';
  }

  // ---------- بالمتر/باللتر/بالقطعة: وحدات البيع ----------
  List<Widget> _buildMeasured(BuildContext context) {
    final color = saleMethodColor(info.method.id, context);
    // دورة 25 (ملاحظة العميل ٢٠٢٦/١٢/٢١): إدخال المنتج العام صار
    // «وحدة البيع + الحجم» بجوار بعضهما — قائمتان منسدلتان بدل صف الشرائح،
    // وحدة البيع اختيارية (تبقى فارغة إن شاء) والحجم كبير/صغير/وسط أو أي
    // حجم يكتبه التاجر. بقية الطرق المقاسة (كيلو/لتر/متر) تحتفظ بوحداتها
    // المتعددة (تعدد اختيار) بالشرائح كما هي.
    final general = info.method.isUnitMulti;
    return [
      if (general) ...[
        _miniTitle(context, 'وحدة البيع والحجم'),
        Row(
          children: [
            Expanded(child: _saleUnitDropdown(context, color)),
            const SizedBox(width: 8),
            Expanded(child: _sizeDropdown(context)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'وحدة البيع اختيارية — اتركها «بدون» والسعر الأساسي في الخطوة ٣ يكفي. الحجم يظهر مع اسم المنتج للزبون (كبير/صغير/وسط أو اكتب حجمك مثل ٦٠٠ مللي).',
          style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context)),
        ),
      ] else ...[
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
      ],
      if (info.method.isUnitMulti) ...[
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
          // دورة 25 (مواصفة التوحيد): نمط القياس كان آخر صف شرائح أحادي
          // الاختيار هنا — صار قائمة منسدلة واحدة.
          DropdownButtonFormField<String>(
            key: ValueKey('measured-dimmode-${info.dimensionMode}'),
            initialValue: info.dimensionMode,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            decoration: InputDecoration(
              labelText: 'نمط القياس (للأطوال والمقاسات)',
              prefixIcon: const Icon(Icons.straighten_rounded, size: 18),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            items: const [
              DropdownMenuItem(
                value: 'linear',
                child: Row(children: [
                  Icon(Icons.height_rounded, size: 17),
                  SizedBox(width: 8),
                  Expanded(child: Text('طولي (متر)')),
                ]),
              ),
              DropdownMenuItem(
                value: 'area',
                child: Row(children: [
                  Icon(Icons.crop_square_rounded, size: 17),
                  SizedBox(width: 8),
                  Expanded(child: Text('طول × عرض')),
                ]),
              ),
              DropdownMenuItem(
                value: 'volume',
                child: Row(children: [
                  Icon(Icons.view_in_ar_rounded, size: 17),
                  SizedBox(width: 8),
                  Expanded(child: Text('طول × عرض × ارتفاع')),
                ]),
              ),
            ],
            onChanged: (v) {
              if (v == null) return;
              info.dimensionMode = v;
              _notify();
            },
          ),
        ],
        const SizedBox(height: 10),
        _sellModeDropdown(context, color),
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

  // ============================================================
  // دورة 25 — ملاحظة العميل ٢٠٢٦/١٢/٢١ (المنتج العام):
  // وحدة البيع + الحجم قائمتان منسدلتان بجوار بعضهما، ووحدة البيع
  // تظل فارغة إن شاء التاجر، والحجم كبير/صغير/وسط أو أي حجم يكتبه.
  // ============================================================

  /// وحدة البيع الواحدة المفعّلة حالياً ('' = بدون وحدة بيع)
  String get _currentSaleUnit {
    final enabled = info.multiUnits.where((u) => u.enabled).toList();
    return enabled.isEmpty ? '' : enabled.first.name;
  }

  /// خيارات وحدة البيع: وحدات الطريقة + مخصصة الجلسة (وحدة واحدة فقط)
  List<String> get _saleUnitOptions {
    final base = <String>[...info.method.units];
    for (final u in info.multiUnits) {
      if (u.name.trim().isNotEmpty && !base.contains(u.name)) base.add(u.name);
    }
    for (final u in _sessionCustomSaleUnits) {
      if (!base.contains(u)) base.add(u);
    }
    return base;
  }

  void _selectSaleUnit(String u) {
    if (u.isEmpty) {
      // «بدون» — الوحدة فارغة بقرار العميل، والتسعير بالسعر الأساسي في (٣)
      info.multiUnits = [];
    } else {
      // وحدة موجودة مسبقاً (ربما معلّمة disabled من القالب) تُفعّل مع الحفاظ
      // على سعرها المحفوظ؛ ووحدة جديدة تُنشأ مفعّلة.
      final existing = info.multiUnits.where((x) => x.name == u).toList();
      if (existing.isNotEmpty) {
        for (final x in existing) {
          x.enabled = true;
        }
        info.multiUnits = existing;
      } else {
        info.multiUnits = [MethodUnit(name: u, enabled: true)];
      }
    }
    _notify();
  }

  Widget _saleUnitDropdown(BuildContext context, Color color) {
    final current = _currentSaleUnit;
    return DropdownButtonFormField<String>(
      key: ValueKey('general-saleunit-$current'),
      initialValue: current,
      isExpanded: true,
      borderRadius: BorderRadius.circular(14),
      decoration: InputDecoration(
        labelText: 'وحدة البيع',
        hintText: 'بدون',
        prefixIcon: Icon(Icons.inventory_2_outlined, size: 18, color: color),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      ),
      items: [
        DropdownMenuItem(
          value: '',
          child: const Text('بدون — وحدة البيع فارغة'),
        ),
        for (final u in _saleUnitOptions)
          DropdownMenuItem(value: u, child: Text(u)),
        DropdownMenuItem(
          value: '__ADD__',
          child: const Row(
            children: [
              Icon(Icons.add_circle_outline_rounded, size: 17),
              SizedBox(width: 6),
              Expanded(child: Text('إضافة وحدة أخرى…')),
            ],
          ),
        ),
      ],
      onChanged: (v) {
        if (v == '__ADD__') {
          _addCustomSaleUnit();
          return;
        }
        if (v == null) return;
        _selectSaleUnit(v);
      },
    );
  }

  Widget _sizeDropdown(BuildContext context) {
    final current = widget.currentSizeName.trim();
    final options = <String>['صغير', 'وسط', 'كبير'];
    for (final s in _sessionCustomSizes) {
      if (s.isNotEmpty && !options.contains(s)) options.add(s);
    }
    if (current.isNotEmpty && !options.contains(current)) options.add(current);
    return DropdownButtonFormField<String>(
      key: ValueKey('general-size-$current'),
      initialValue: current,
      isExpanded: true,
      borderRadius: BorderRadius.circular(14),
      decoration: InputDecoration(
        labelText: 'الحجم',
        hintText: 'كبير / صغير / وسط',
        prefixIcon: const Icon(Icons.photo_size_select_large_rounded, size: 18),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      ),
      items: [
        DropdownMenuItem(
          value: '',
          child: const Text('بدون حجم'),
        ),
        for (final s in options) DropdownMenuItem(value: s, child: Text(s)),
        DropdownMenuItem(
          value: '__ADD__',
          child: const Row(
            children: [
              Icon(Icons.add_circle_outline_rounded, size: 17),
              SizedBox(width: 6),
              Expanded(child: Text('حجم آخر…')),
            ],
          ),
        ),
      ],
      onChanged: (v) {
        if (v == '__ADD__') {
          _addCustomSize();
          return;
        }
        if (v == null) return;
        widget.onSizeName?.call(v);
        _notify();
      },
    );
  }

  Future<void> _addCustomSaleUnit() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'إضافة وحدة بيع',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: methodInputDecoration(
            ctx,
            hint: 'اكتب الوحدة التي تشتهيها…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    // المتحكم لا يُدمَّر فور الإغلاق — حركة خروج الحوار ما زالت تستخدمه
    if (name == null || name.isEmpty || !mounted) return;
    if (!_sessionCustomSaleUnits.contains(name)) {
      _sessionCustomSaleUnits.add(name);
    }
    _selectSaleUnit(name);
  }

  Future<void> _addCustomSize() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'حجم آخر',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: methodInputDecoration(
            ctx,
            hint: 'مثال: ٦٠٠ مللي، ١ لتر…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    // المتحكم لا يُدمَّر فور الإغلاق — حركة خروج الحوار ما زالت تستخدمه
    if (name == null || name.isEmpty || !mounted) return;
    if (!_sessionCustomSizes.contains(name)) {
      _sessionCustomSizes.add(name);
    }
    widget.onSizeName?.call(name);
    _notify();
  }

  /// v16.47.3: حقل الحد الأدنى بالمبلغ — يتبع طريقة البيع ويزامن المحرك.
  Widget _minAmountField(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: const ValueKey('weight-min-amount'),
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
            info.syncMinMode();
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
      ],
    );
  }

  /// v16.47.3: حقل الحد الأدنى بالجرام — يتبع طريقة البيع ويزامن المحرك.
  Widget _minGramsField(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: const ValueKey('weight-min-grams'),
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
            if (info.minGrams < 0) info.minGrams = 0;
            info.syncMinMode();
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
    );
  }

  /// طريقة البيع للزبون (بالوحدة/بالمبلغ/الاثنان) — دورة 25: كانت شرائح
  /// ثلاثة في الطريقتين (الكيلو والمقاسة) — صارت قائمة منسدلة واحدة.
  Widget _sellModeDropdown(BuildContext context, Color color) {
    final weight = info.method.isWeight;
    final unitWord = weight ? 'بالوزن' : 'بالوحدة';
    final labels = {
      'unit': '$unitWord فقط',
      'amount': 'بالمبلغ فقط',
      // v16.47.4 (طلب العميل ٠١/٠١): «بالوزن وبالمبلغ» — الواو أصح من «أو»
      // لأن الطريقتين تُتاحان معاً للزبون.
      'both': '$unitWord وبالمبلغ',
    };
    return DropdownButtonFormField<String>(
      key: ValueKey('sellmode-${info.sellMode}'),
      initialValue: info.sellMode,
      isExpanded: true,
      borderRadius: BorderRadius.circular(14),
      decoration: InputDecoration(
        labelText: 'طريقة البيع للزبون',
        prefixIcon: Icon(Icons.storefront_rounded, size: 18, color: color),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      items: [
        for (final e in labels.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        info.sellMode = v;
        // v16.47.3: الحد الأدنى يتبع طريقة البيع — لا قائمة منسدلة ثانية.
        info.syncMinMode();
        _notify();
      },
    );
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
        fontWeight: FontWeight.w600,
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
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
