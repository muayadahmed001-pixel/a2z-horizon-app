import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/format.dart';

void main() {
  test('Money.parse و fmt — دقة الوحدات الصغرى', () {
    expect(Money.parse('2,500'), 250000);
    expect(Money.parse('2500.5'), 250050);
    expect(Money.fmt(250000), '2,500');
    expect(Money.fmt(250500, withSymbol: true), '2,505 ر.ي');
    // REQ العميل 30/11: الريال اليمني أرقام صحيحة دائماً — لا «سنتات» تظهر أبداً
    expect(Money.fmt(250550, withSymbol: true), '2,506 ر.ي');
    expect(Money.allowsDecimals('YER'), isFalse);
    expect(Money.allowsDecimals('USD'), isTrue);
    expect(Money.parseCur('2500.7', cur: 'YER'), 250100); // تقرب لأقرب ريال (2500.7 → 2501)
    expect(Money.parseCur('2500.5', cur: 'USD'), 250050);
    expect(Money.parse('-5'), -1);
  });

  test('Grams — المليغرام', () {
    expect(Grams.parse('2.5'), 2500);
    expect(Grams.fmt(2500), '2.5');
    expect(Grams.fmt(25000), '25');
  });

  test('الثوابت — الأدوار والحسابات', () {
    expect(Roles.client, 'CLIENT');
    expect(Acct.clientCash, '2101');
    // النظام المالي الموسع (REQ العميل 2/12): 2101 كاش + 2102 معادن + 2103 تجار
    // + 2104 مزودين + 2105 لوجستيات + 2106 قسائم + 2107 إهداء السلات + 2108 مستحقات التجار
    expect(Acct.liabilities.length, 8);
    expect(Acct.vouchersEscrow, '2106');
    expect(Acct.giftEscrow, '2107');
    expect(Acct.merchantPending, '2108');
    expect(OrderStatus.labels[OrderStatus.pending], 'بانتظار تأكيد المتجر');
  });
}
