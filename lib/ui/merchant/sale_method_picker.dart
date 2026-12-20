import 'package:flutter/material.dart';

import '../../core/sale_methods.dart';
import '../../core/theme.dart';

/// Explicitly selects one of the six product-entry methods from the reference UI.
/// The caller keeps its existing product model and save flow.
class SaleMethodPicker extends StatelessWidget {
  final String selectedId;
  final ValueChanged<SaleMethod> onSelected;

  const SaleMethodPicker({
    super.key,
    required this.selectedId,
    required this.onSelected,
  });

  static IconData _iconFor(String id) => switch (id) {
    'food_cafe' => Icons.restaurant_menu_rounded,
    'weight_price' => Icons.scale_rounded,
    'variants_color' => Icons.checkroom_rounded,
    'meter_price' => Icons.straighten_rounded,
    'liter_price' => Icons.water_drop_rounded,
    _ => Icons.inventory_2_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final color = A2Z.commerceOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'اختر طريقة إدخال المنتج',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                ),
                Text(
                  '٦ طرق',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: A2Z.ink3Of(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              'اختر نوع البيع المناسب؛ تتغير حقول الوحدات والتشكيلات والتسعير تلقائياً.',
              style: TextStyle(
                fontSize: 11,
                height: 1.45,
                color: A2Z.ink3Of(context),
              ),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: kSaleMethods.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 82,
              ),
              itemBuilder: (context, index) {
                final method = kSaleMethods[index];
                final selected = method.id == selectedId;
                final border = selected ? color : A2Z.lineOf(context);
                return Semantics(
                  button: true,
                  selected: selected,
                  label:
                      '${method.shortName}، وحدة البيع ${method.defaultUnit}',
                  hint: method.summary,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onSelected(method),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? color.withValues(alpha: 0.07)
                              : A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: border,
                            width: selected ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: selected
                                    ? color.withValues(alpha: 0.14)
                                    : A2Z.softBgOf(context),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                _iconFor(method.id),
                                size: 18,
                                color: selected ? color : A2Z.ink3Of(context),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    method.shortName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.2,
                                      fontWeight: FontWeight.w900,
                                      color: selected
                                          ? color
                                          : A2Z.inkOf(context),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'بالـ${method.defaultUnit}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: A2Z.ink3Of(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 16,
                                color: color,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              kSaleMethods
                  .firstWhere(
                    (method) => method.id == selectedId,
                    orElse: () => kSaleMethods.last,
                  )
                  .summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.45,
                color: A2Z.ink3Of(context),
              ),
            ),
          ],
        );
      },
    );
  }
}
