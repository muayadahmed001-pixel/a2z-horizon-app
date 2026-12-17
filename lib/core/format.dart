// ============================================================
// أدوات التنسيق — المبالغ (أعداد صحيحة بوحدة 0.01) والتواريخ
// ============================================================
import 'package:intl/intl.dart';
import 'constants.dart';

/// كل المبالغ المخزنة أعداد صحيحة بوحدة المئات (0.01) لضمان دقة مالية مطلقة.
/// مثال: 3347798089 يعني 33,477,980.89
class Money {
  static final NumberFormat _fmt = NumberFormat('#,##0.##', 'en');
  static final NumberFormat _fmt2 = NumberFormat('#,##0.00', 'en');
  static final NumberFormat _fmtInt = NumberFormat('#,##0', 'en');

  /// تحويل نص مبلغ مُدخل (مثال 2500 أو 2500.5) إلى وحدات صغرى
  static int parse(String input) {
    final cleaned = input.replaceAll(RegExp(r'[,\s،]'), '');
    final v = double.tryParse(cleaned);
    if (v == null || v < 0 || !v.isFinite) return -1;
    return (v * 100).round();
  }

  /// العملات التي لا كسور فيها (الريال اليمني أرقام صحيحة دائماً — REQ العميل 30/11: لا «سنتات» في YER)
  static const Set<String> zeroDecimal = {'YER'};

  static String fmt(int minor, {bool withSymbol = false, String cur = 'YER'}) {
    final int m = zeroDecimal.contains(cur) ? ((minor + 50) ~/ 100) * 100 : minor;
    final d = m / 100.0;
    final s = m % 100 == 0 ? _fmt.format(d) : _fmt2.format(d);
    return withSymbol ? '$s ${Currencies.symbolOf(cur)}' : s;
  }

  /// تحويل نص مبلغ مُدخل إلى وحدات صغرى مع تقييد الكسور حسب العملة (YER: أرقام صحيحة فقط)
  static int parseCur(String input, {String cur = 'YER'}) {
    final v = parse(input);
    if (v < 0) return -1;
    if (!zeroDecimal.contains(cur)) return v;
    final whole = (v + 50) ~/ 100;
    return whole * 100;
  }

  /// هل العملة تقبل كسوراً؟
  static bool allowsDecimals(String cur) => !zeroDecimal.contains(cur);

  /// عدد المنازل المسموح في حقل الإدخال
  static int inputDecimals(String cur) => zeroDecimal.contains(cur) ? 0 : 2;

  static String fmtInt(int v) => _fmtInt.format(v);

  /// عرض أختام الجيوب كما في الويب: YER-N (رقمي) وهكذا
  static String pocketLabel(String cur) => cur;
}

class Grams {
  /// الغرامات تُخزن بالملليغرام (0.001 غرام) أعداد صحيحة
  static int parse(String input) {
    final v = double.tryParse(input.replaceAll(RegExp(r'[,\s،]'), ''));
    if (v == null || v <= 0 || !v.isFinite) return -1;
    return (v * 1000).round();
  }

  static String fmt(int milli) {
    final g = milli / 1000.0;
    if (g == g.roundToDouble()) return g.toStringAsFixed(0);
    return g.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
}

class Dates {
  static String nowIso() => DateTime.now().toIso8601String();
  static String dayKey(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
  static String todayKey() => dayKey(DateTime.now());

  static String fmtTime(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String fmtDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  static String fmtFull(String iso) => '${fmtDate(iso)} • ${fmtTime(iso)}';

  /// منذ كم — عرض إنساني (تصريف عربي صحيح: دقيقة/دقيقتين/دقائق)
  static String ago(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      final String word = m == 1 ? 'دقيقة' : (m == 2 ? 'دقيقتين' : (m <= 10 ? 'دقائق' : 'دقيقة'));
      return 'قبل $m $word';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      final String word = h == 1 ? 'ساعة' : (h == 2 ? 'ساعتين' : (h <= 10 ? 'ساعات' : 'ساعة'));
      return 'قبل $h $word';
    }
    return fmtDate(iso);
  }
}

String formatMoney(num amount, [String cur = 'YER']) => Money.fmt(amount is int ? amount : amount.toInt(), withSymbol: true, cur: cur);

/// تنسيق مباشر لمبالغ الخادم النصية (decimal strings مثل 500000.00000000)
class ServerAmt {
  static final NumberFormat _i = NumberFormat('#,##0', 'en');
  static final NumberFormat _d = NumberFormat('#,##0.##', 'en');

  static String fmt(String v, {String? cur}) {
    var d = double.tryParse(v.replaceAll(',', '')) ?? 0;
    if (Money.zeroDecimal.contains(cur ?? '')) d = d.roundToDouble();
    if (d == 0) return '0';
    return (d == d.truncateToDouble() ? _i : _d).format(d);
  }

  /// مبلغ خادم + رمز العملة
  static String withCur(String v, String cur) => '${fmt(v, cur: cur)} ${Currencies.symbolOf(cur)}';
}
