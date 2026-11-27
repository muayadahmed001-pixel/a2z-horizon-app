import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/format.dart';

void main() {
  test('Money.parse و fmt — دقة الوحدات الصغرى', () {
    expect(Money.parse('2,500'), 250000);
    expect(Money.parse('2500.5'), 250050);
    expect(Money.fmt(250000), '2,500');
    expect(Money.fmt(250500, withSymbol: true), '2,505 ر.ي');
    expect(Money.fmt(250550, withSymbol: true), '2,505.50 ر.ي');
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
    expect(Acct.liabilities.length, 5);
    expect(OrderStatus.labels[OrderStatus.pending], 'بانتظار تأكيد المتجر');
  });
}
