// ============================================================
// A2Z HORIZON — قائمة إدخال v3 المرجعية (نشاط ← رمز منتج)
// على هيئة قائمتين منسدلتين أنيقتين بنمط قائمة اختيار حساب
// الدفع (طلب العميل)، ومطابقة لقاعدة التوحيد «٣+ خيارات =
// قائمة منسدلة». اختيار النشاط يبدّل طريقة المحرك، واختيار
// الرمز يجهّز القسم/الوحدات/القوالب تلقائياً كالمرجع.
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

/// قائمة إدخال الأنشطة v3 — نشاط منسدل ثم رمز منتج منسدل (طلب العميل)
class EntryMenu extends StatelessWidget {
  /// مجموعة النشاط المختارة (null = تلقائي من الاسم/القسم)
  final EntryGroup? selectedGroup;
  /// رمز المنتج المختار (null = بلا رمز)
  final EntrySymbol? selectedSymbol;
  final ValueChanged<EntryGroup?> onGroupSelected;
  final ValueChanged<EntrySymbol?> onSymbolSelected;

  const EntryMenu({
    super.key,
    required this.selectedGroup,
    required this.selectedSymbol,
    required this.onGroupSelected,
    required this.onSymbolSelected,
  });

  @override
  Widget build(BuildContext context) {
    final color = A2Z.commerceOf(context);
    final gid = selectedGroup?.id;
    final sid = selectedSymbol?.id;
    final group = selectedGroup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- القائمة الأولى: نشاط المتجر ----------
        DropdownButtonFormField<String>(
          key: ValueKey('entry-group-$gid'),
          initialValue: gid,
          isExpanded: true,
          borderRadius: BorderRadius.circular(14),
          decoration: InputDecoration(
            labelText: 'نشاط المتجر',
            hintText: 'تلقائي — من اسم المنتج والقسم',
            prefixIcon: Icon(
              gid != null ? entryGroupIcon(gid) : Icons.storefront_rounded,
              size: 19,
              color: color,
            ),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          items: [
            DropdownMenuItem(
              value: '',
              child: _itemRow(
                context,
                Icons.auto_awesome_rounded,
                'تلقائي — من اسم المنتج والقسم',
                'يجهّز النظام طريقة البيع أثناء الكتابة',
              ),
            ),
            for (final g in kEntryGroups)
              DropdownMenuItem(
                value: g.id,
                child: _itemRow(
                  context,
                  entryGroupIcon(g.id),
                  g.shortTitle,
                  g.badge,
                ),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            if (v.isEmpty) {
              onGroupSelected(null);
              return;
            }
            for (final g in kEntryGroups) {
              if (g.id == v) {
                onGroupSelected(g);
                return;
              }
            }
          },
        ),
        const SizedBox(height: 10),

        // ---------- القائمة الثانية: رمز المنتج ----------
        DropdownButtonFormField<String>(
          key: ValueKey('entry-symbol-$sid'),
          initialValue: sid,
          isExpanded: true,
          borderRadius: BorderRadius.circular(14),
          decoration: InputDecoration(
            labelText: 'رمز المنتج',
            hintText: group == null ? 'اختر النشاط أولاً' : 'اختر رمزاً لتجهيز الحقول',
            prefixIcon: Icon(
              sid != null ? entrySymbolIcon(sid) : Icons.category_rounded,
              size: 19,
              color: color,
            ),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          items: group == null
              ? [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('اختر نشاط المتجر أولاً'),
                  ),
                ]
              : [
                  for (final s in group.symbols)
                    DropdownMenuItem(
                      value: s.id,
                      child: _itemRow(
                        context,
                        entrySymbolIcon(s.id),
                        s.label,
                        s.defaultCategory,
                      ),
                    ),
                ],
          onChanged: (v) {
            if (v == null || group == null) return;
            for (final s in group.symbols) {
              if (s.id == v) {
                onSymbolSelected(s);
                return;
              }
            }
            onSymbolSelected(null);
          },
        ),
        const SizedBox(height: 8),
        Text(
          'اختيار النشاط والرمز يجهّز طريقة البيع والقسم والوحدات والمقاسات تلقائياً. يمكنك تركه تلقائياً ودخول الصنف مباشرة.',
          style: TextStyle(
            fontSize: 10.5,
            height: 1.5,
            color: A2Z.ink3Of(context),
          ),
        ),
      ],
    );
  }

  /// صف عنصر منسدل: أيقونة مصبوغة + عنوان + سطر فرعي — كقائمة حساب الدفع
  Widget _itemRow(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
  ) {
    final color = A2Z.commerceOf(context);
    return Row(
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
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: A2Z.inkOf(context),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
