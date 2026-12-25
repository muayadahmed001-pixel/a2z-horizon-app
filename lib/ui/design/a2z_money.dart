// ============================================================
// A2Z Design Language 2.0 — عرض المبالغ
// A2ZMoneyText: يعرض المبلغ عبر Money.fmt (وحدات صغرى 0.01)
// مع رمز العملة (ر.ي افتراضياً) بأسلوب موحد واعي بالثيم.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import 'foundation.dart';

class A2ZMoneyText extends StatelessWidget {
  const A2ZMoneyText(
    this.minor, {
    super.key,
    this.currency = 'YER',
    this.withSymbol = true,
    this.style,
    this.tone,
    this.showSign = false,
    this.negativeAsDanger = true,
    this.textAlign,
  });

  /// المبلغ بالوحدات الصغرى (0.01) — نفس اصطلاح [Money].
  final int minor;
  final String currency;
  final bool withSymbol;
  final TextStyle? style;
  final A2ZTone? tone;
  final bool showSign;
  final bool negativeAsDanger;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final A2ZTokens t = A2ZTokens.of(context);
    final ColorScheme cs = Theme.of(context).colorScheme;

    final String sign = showSign
        ? (minor > 0 ? '+' : (minor < 0 ? '-' : ''))
        : (minor < 0 ? '-' : '');
    final String amount = Money.fmt(minor.abs(), withSymbol: withSymbol, cur: currency);
    final String text = '$sign$amount';

    Color? color;
    if (tone != null) {
      color = a2zToneColors(context, tone!).fg;
    } else if (negativeAsDanger && minor < 0) {
      color = t.danger;
    }

    final TextStyle base = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: color ?? cs.onSurface,
      height: 1.3,
    );

    return Text(
      text,
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: base.merge(style),
    );
  }
}
