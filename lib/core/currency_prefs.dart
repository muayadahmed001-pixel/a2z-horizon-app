// ============================================================
// A2Z HORIZON — تخزين تخصيص العملة (v16.8 — REQ العميل)
// «يستطيع المستخدم تغيير رمز العملة إلى ما يشاء (مثلاً يريال اليمن
// بدل الدولار)» — يُحفظ التخصيص محلياً (SharedPreferences) ويُطبق
// على كل تنسيقات المبالغ في التطبيق كله عبر Currencies.setCustom.
// نمط التخزين: JSON واحد لكل العملة (كما في AppLock).
// ============================================================
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';

class CurrencyPrefs {
  CurrencyPrefs._();

  static const String _storeKey = 'a2z_currency_customization';

  /// تحميل التخصيصات المحفوظة وتطبيقها على Currencies — يُستدعى مرة
  /// واحدة في bootstrap قبل أي عرض للمبالغ.
  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_storeKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((cur, v) {
        if (v is! Map) return;
        final name = v['name']?.toString();
        final symbol = v['symbol']?.toString();
        Currencies.setCustom(cur.toString(), name: name, symbol: symbol);
      });
    } catch (_) {
      // تلف تخزين غير متوقع → نتجاهل ونبقى على الرسمي
    }
  }

  /// حفظ تخصيص عملة (القيم الفارغة تعيد الرسمي) + تطبيق فوري
  static Future<void> save(String cur, {String? name, String? symbol}) async {
    Currencies.setCustom(cur, name: name, symbol: symbol);
    try {
      final p = await SharedPreferences.getInstance();
      final store = <String, Map<String, String>>{};
      for (final c in Currencies.all) {
        if (Currencies.isCustomized(c)) {
          // نستخرج القيم الحالية من nameOf/symbolOf مقابل الرسمي
          final n = Currencies.nameOf(c);
          final s = Currencies.symbolOf(c);
          store[c] = {
            if (n != (Currencies.names[c] ?? c)) 'name': n,
            if (s != (Currencies.symbols[c] ?? c)) 'symbol': s,
          };
        }
      }
      await p.setString(_storeKey, jsonEncode(store));
    } catch (_) {}
  }

  /// إعادة كل العملات للرسمي
  static Future<void> resetAll() async {
    for (final c in Currencies.all) {
      Currencies.setCustom(c); // بلا قيم = إزالة
    }
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_storeKey);
    } catch (_) {}
  }
}
