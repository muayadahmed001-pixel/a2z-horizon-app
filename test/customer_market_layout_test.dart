import 'package:a2z_horizon/ui/customer/customer_market.dart';
import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('شبكة منتجات سوق العميل المتجاوبة', () {
    test('تعرض عمودين في عرض الهاتف', () {
      expect(customerMarketProductColumnsForWidth(320), 2);
      expect(customerMarketProductColumnsForWidth(599), 2);
    });

    test('تنتقل إلى ثلاثة أعمدة في العرض المتوسط', () {
      expect(customerMarketProductColumnsForWidth(600), 3);
      expect(customerMarketProductColumnsForWidth(899), 3);
    });

    test('تستخدم أربعة أعمدة في المساحات الواسعة', () {
      expect(customerMarketProductColumnsForWidth(900), 4);
      expect(customerMarketProductColumnsForWidth(1200), 4);
    });
  });

  group('جاهزية منتجات السوق', () {
    Product product({
      required bool priced,
      required int stock,
      String name = 'منتج اختبار',
      String stockType = 'STOCK',
      String desc = '',
      String category = '',
      String barcode = '',
    }) {
      final info = ProductMethodInfo.blank(saleMethodById('unit_general'))
        ..priced = priced;
      return Product(
        id: 15,
        storeId: 2,
        name: name,
        desc: desc,
        category: category,
        barcode: barcode,
        price: priced ? 25000 : 0,
        stock: stock,
        stockType: stockType,
        emoji: '',
        active: 1,
        attributesJson: '{"${ProductMethodInfo.attrKey}":${info.encode()}}',
      );
    }

    test('تخفي غير المسعّر ومخزون الصفر وتبقي الطلب عند الطلب والوقت', () {
      expect(
        customerMarketProductIsReady(product(priced: false, stock: 8)),
        isFalse,
      );
      expect(
        customerMarketProductIsReady(product(priced: true, stock: 0)),
        isFalse,
      );
      expect(
        customerMarketProductIsReady(product(priced: true, stock: 3)),
        isTrue,
      );
      expect(
        customerMarketProductIsReady(
          product(priced: true, stock: 0, stockType: 'ON_DEMAND'),
        ),
        isTrue,
      );
      expect(
        customerMarketProductIsReady(
          product(priced: true, stock: 0, stockType: 'TIME'),
        ),
        isTrue,
      );
    });

    test('البحث يطابق الاسم والوصف والقسم والباركود بعد تطبيع العربية', () {
      final item = product(
        priced: true,
        stock: 2,
        name: 'قماشٌ مُطرّز',
        category: 'أقمشة وستائر',
        barcode: 'ABC-123',
      );
      expect(customerMarketProductMatchesQuery(item, 'قماش مطرز'), isTrue);
      expect(customerMarketProductMatchesQuery(item, 'اقمشه'), isTrue);
      expect(customerMarketProductMatchesQuery(item, 'abc 123'), isTrue);
      expect(customerMarketProductMatchesQuery(item, 'هاتف'), isFalse);
      expect(customerMarketProductMatchesQuery(item, '  '), isTrue);
    });
  });
}
