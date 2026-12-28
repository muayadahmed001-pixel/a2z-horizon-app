// ============================================================
// A2Z HORIZON — قائمة إدخال v3 المرجعية (مجموعة نشاط ← رمز منتج)
// التاجر يختار مجموعة النشاط (١٠ مجموعات) ثم رمز المنتج داخلها،
// فتُجهَّز طريقة البيع والقسم والوحدات/القوالب تلقائياً كالمرجع.
// الأيقونات Material بدل الإيموجي (مواصفة التوحيد §4).
// ============================================================
import 'package:flutter/material.dart';

import '../../core/sale_methods.dart';
import '../../core/theme.dart';

/// أيقونة مجموعة النشاط
IconData entryGroupIcon(String id) => switch (id) {
      'weight_price' => Icons.scale_rounded,
      'food_cafe' => Icons.lunch_dining_rounded,
      'variants_color' => Icons.checkroom_rounded,
      'electronics_card' => Icons.smartphone_rounded,
      'appliances_energy' => Icons.bolt_rounded,
      'grocery_card' => Icons.shopping_cart_rounded,
      'pharmacy_card' => Icons.medication_rounded,
      'meter_price' => Icons.straighten_rounded,
      'liter_price' => Icons.local_gas_station_rounded,
      'auto_industrial' => Icons.tire_repair_rounded,
      _ => Icons.inventory_2_rounded,
    };

/// أيقونة رمز المنتج
IconData entrySymbolIcon(String id) => switch (id) {
      // بالوزن
      'sym_meat' => Icons.kebab_dining_rounded,
      'sym_poultry' => Icons.egg_alt_rounded,
      'sym_fish' => Icons.set_meal_rounded,
      'sym_fruit' => Icons.eco_rounded,
      'sym_spice' => Icons.grass_rounded,
      'sym_cheese' => Icons.breakfast_dining_rounded,
      'sym_flour' => Icons.grain_rounded,
      'sym_weight_gen' => Icons.scale_rounded,
      // وجبات ومطاعم
      'sym_food' => Icons.dinner_dining_rounded,
      'sym_portions' => Icons.restaurant_menu_rounded,
      'sym_sizes' => Icons.lunch_dining_rounded,
      'sym_bakery' => Icons.bakery_dining_rounded,
      'sym_juice' => Icons.local_drink_rounded,
      'sym_cafe' => Icons.local_cafe_rounded,
      'sym_sweets' => Icons.cake_rounded,
      'sym_icecream' => Icons.icecream_rounded,
      // مقاسات وألوان
      'sym_clothes' => Icons.checkroom_rounded,
      'sym_shoes' => Icons.ice_skating_rounded,
      'sym_bags' => Icons.shopping_bag_rounded,
      // إلكترونيات
      'sym_phones' => Icons.smartphone_rounded,
      'sym_laptops' => Icons.laptop_rounded,
      'sym_modems' => Icons.router_rounded,
      'sym_headsets' => Icons.headphones_rounded,
      'sym_chargers' => Icons.power_rounded,
      'sym_phone_acc' => Icons.phone_android_rounded,
      'sym_phone_parts' => Icons.memory_rounded,
      'sym_tv' => Icons.tv_rounded,
      'sym_receivers' => Icons.satellite_alt_rounded,
      // كهربائيات وطاقة
      'sym_batteries' => Icons.battery_full_rounded,
      'sym_solar' => Icons.wb_sunny_rounded,
      'sym_washers' => Icons.local_laundry_service_rounded,
      'sym_juicers' => Icons.blender_rounded,
      'sym_appliances' => Icons.home_rounded,
      'sym_electrical' => Icons.electrical_services_rounded,
      // بقالة
      'sym_grocery_general' => Icons.inventory_2_rounded,
      'sym_grocery' => Icons.shopping_basket_rounded,
      'sym_canned' => Icons.kitchen_rounded,
      'sym_cold_drinks' => Icons.ac_unit_rounded,
      'sym_snacks' => Icons.fastfood_rounded,
      'sym_home_clean' => Icons.cleaning_services_rounded,
      // صيدلية
      'sym_pharmacy' => Icons.medication_rounded,
      'sym_cosmetics' => Icons.face_retouching_natural_rounded,
      'sym_baby' => Icons.child_care_rounded,
      // أطوال
      'sym_length_gen' => Icons.straighten_rounded,
      'sym_sofa' => Icons.chair_rounded,
      'sym_fabric' => Icons.texture_rounded,
      'sym_carpet' => Icons.layers_rounded,
      'sym_wire' => Icons.cable_rounded,
      // سوائل
      'sym_liter_general' => Icons.inventory_2_rounded,
      'sym_pump' => Icons.local_gas_station_rounded,
      'sym_oil' => Icons.opacity_rounded,
      'sym_detergent' => Icons.soap_rounded,
      // قطع غيار
      'sym_tires' => Icons.tire_repair_rounded,
      'sym_spare_parts' => Icons.build_circle_rounded,
      'sym_industrial' => Icons.precision_manufacturing_rounded,
      'sym_general' => Icons.inventory_2_rounded,
      _ => Icons.inventory_2_rounded,
    };

/// بطاقة قسم قابلة للفتح بعنوان يعرض الاختيار الحالي (كتويجات «details» بالمرجع)
class _ExpandCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;
  const _ExpandCard({
    required this.icon,
    required this.title,
    required this.open,
    required this.onToggle,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final color = A2Z.commerceOf(context);
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    Text(
                      trailing!,
                      style: TextStyle(
                        fontSize: 10,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: A2Z.ink3Of(context),
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// قائمة إدخال الأنشطة — مجموعتان من التحديد (نشاط ← رمز) كما في المرجع v3
class EntryMenu extends StatefulWidget {
  /// مجموعة النشاط المختارة (null = لم تُختر بعد)
  final EntryGroup? selectedGroup;
  /// رمز المنتج المختار (null = لم يُختر بعد)
  final EntrySymbol? selectedSymbol;
  final ValueChanged<EntryGroup> onGroupSelected;
  final ValueChanged<EntrySymbol> onSymbolSelected;

  const EntryMenu({
    super.key,
    required this.selectedGroup,
    required this.selectedSymbol,
    required this.onGroupSelected,
    required this.onSymbolSelected,
  });

  @override
  State<EntryMenu> createState() => _EntryMenuState();
}

class _EntryMenuState extends State<EntryMenu> {
  bool _groupsOpen = false;
  bool _symbolsOpen = false;

  @override
  void initState() {
    super.initState();
    _groupsOpen = widget.selectedGroup == null;
    _symbolsOpen =
        widget.selectedGroup != null && widget.selectedSymbol == null;
  }

  @override
  void didUpdateWidget(EntryMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    // فتح قائمة الرموز عند اختيار مجموعة، وفتح المجموعات عند بدء نموذج جديد
    if (widget.selectedGroup?.id != oldWidget.selectedGroup?.id) {
      if (widget.selectedGroup == null) {
        _groupsOpen = true;
        _symbolsOpen = false;
      } else {
        _groupsOpen = false;
        _symbolsOpen = widget.selectedSymbol == null;
      }
    }
    if (widget.selectedSymbol?.id != oldWidget.selectedSymbol?.id &&
        widget.selectedSymbol == null &&
        widget.selectedGroup != null) {
      _symbolsOpen = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.selectedGroup;
    final s = widget.selectedSymbol;
    final color = A2Z.commerceOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ExpandCard(
          icon: g != null ? entryGroupIcon(g.id) : Icons.grid_view_rounded,
          title: g != null ? g.shortTitle : 'اختر طريقة البيع',
          trailing: g == null ? '١٠ أنشطة' : null,
          open: _groupsOpen,
          onToggle: () => setState(() => _groupsOpen = !_groupsOpen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: kEntryGroups.length,
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 78,
                ),
                itemBuilder: (context, index) {
                  final group = kEntryGroups[index];
                  final active = g?.id == group.id;
                  final border = active ? color : A2Z.lineOf(context);
                  return Semantics(
                    button: true,
                    selected: active,
                    label: group.title,
                    hint: group.subtitle,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: () => widget.onGroupSelected(group),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? color.withValues(alpha: 0.07)
                                : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: border,
                              width: active ? 1.6 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    entryGroupIcon(group.id),
                                    size: 17,
                                    color: active
                                        ? color
                                        : A2Z.ink3Of(context),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                group.shortTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.2,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? color
                                      : A2Z.inkOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                group.badge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  color: A2Z.ink3Of(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (g == null) ...[
                const SizedBox(height: 8),
                Text(
                  'اختر نشاط متجرك ثم رمز المنتج لتظهر حقول الإدخال — أو جهّز النظام الحقول تلقائياً عند الحفظ.',
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.5,
                    color: A2Z.ink3Of(context),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (g != null) ...[
          const SizedBox(height: 10),
          _ExpandCard(
            icon: s != null ? entrySymbolIcon(s.id) : Icons.category_rounded,
            title: s != null ? s.label : 'اختر رمز المنتج',
            trailing: '${g.symbols.length} رمز',
            open: _symbolsOpen,
            onToggle: () => setState(() => _symbolsOpen = !_symbolsOpen),
            child: LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 560 ? 4 : 3;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: g.symbols.length,
                  gridDelegate:
                      SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    mainAxisExtent: 76,
                  ),
                  itemBuilder: (context, index) {
                    final sym = g.symbols[index];
                    final active = s?.id == sym.id;
                    return Semantics(
                      button: true,
                      selected: active,
                      label: sym.label,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: () => widget.onSymbolSelected(sym),
                          child: Container(
                            decoration: BoxDecoration(
                              color: active
                                  ? color.withValues(alpha: 0.07)
                                  : A2Z.surfaceOf(context),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: active ? color : A2Z.lineOf(context),
                                width: active ? 1.6 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  entrySymbolIcon(sym.id),
                                  size: 19,
                                  color: active ? color : A2Z.ink3Of(context),
                                ),
                                const SizedBox(height: 5),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: Text(
                                    sym.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10,
                                      height: 1.25,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: active
                                          ? color
                                          : A2Z.inkOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
