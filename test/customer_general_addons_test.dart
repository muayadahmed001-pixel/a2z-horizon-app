import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/ui/customer/method_storefront_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('إضافة الوحدة العامة تظهر للعميل وتدخل في السعر الحي', (
    tester,
  ) async {
    final method = kSaleMethods.firstWhere((item) => item.isUnitMulti);
    final info = ProductMethodInfo.blank(method);
    info.multiUnits.first.price = 100000;
    info.addons.add(
      MethodOption(id: 'wrap', name: 'تغليف', price: 50000, enabled: true),
    );
    final product = Product(
      id: 11,
      storeId: 4,
      name: 'هدية',
      desc: '',
      category: 'هدايا',
      price: 100000,
      stock: 20,
      unit: 'قطعة',
      emoji: '',
      active: 1,
    );
    final store = Store(
      id: 4,
      ownerId: 1,
      name: 'متجر الهدايا',
      category: 'هدايا',
      emoji: '',
      type: 'HQ',
      parentId: null,
      status: 'ACTIVE',
      isOpen: 1,
      minFreeDelivery: 0,
      rating: 4.5,
      createdAt: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MethodProductDetailPage(
          product: product,
          info: info,
          variants: const [],
          store: store,
          isFav: false,
          onToggleFav: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('إضافات اختيارية'), findsOneWidget);
    expect(find.text('1,000'), findsOneWidget);
    await tester.ensureVisible(find.text('تغليف'));
    await tester.tap(find.text('تغليف'));
    await tester.pumpAndSettle();
    expect(find.text('1,500'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
