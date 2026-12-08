// ============================================================
// A2Z HORIZON — محلل أوامر الشراء العربية (v16.12)
// طلب العميل 6/12: للمنتجات بالكيلو يكتب الزبون المبلغ ويحسب النظام
// الكمية المساوية فوراً (نمط الوقود) — الأمر يدخل مكتوباً أو صوتياً:
// «بالفين سمك» «اطلبني خمس ألف طماطم» «السماك بالفين» «ثلاث مية».
// المحلل يخرج أول مبلغ مالي من النص بالوحدة الكبرى (ر.ي) — مدعوم
// بالأرقام (2000 / ٥٠٠٠ / 2,500) وبالألفاظ الشائعة (الفين، خمس ألف،
// نص ألف، ميتين، ثلاث مية، مليونين…)، وتُعامل الفروق الإملائية
// (ألف/الف، مية/مئه، ثنتين/اثنين) بالتطبيع قبل المقارنة.
// المبلغ المكتشف يعرض للزبون مع الكمية المحسوبة ليؤكد أو يصحح.
// ============================================================

class ArabicCommandParser {
  ArabicCommandParser._();

  /// أرقام عربية-هندية وفارسية → ASCII
  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  static const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

  /// مضاعِفات الألفاظ — المفتاح مطبَّع (ة→ه، أ→ا، ى→ي، حذف الهمزات)
  static const Map<String, double> _units = {
    'واحد': 1,
    'اثنين': 2,
    'ثنتين': 2,
    'تنين': 2,
    'ثلاث': 3,
    'ثلاثه': 3,
    'اربع': 4,
    'اربعه': 4,
    'خمس': 5,
    'خمسه': 5,
    'ست': 6,
    'سته': 6,
    'سبع': 7,
    'سبعه': 7,
    'ثمان': 8,
    'ثماني': 8,
    'ثمانيه': 8,
    'تسع': 9,
    'تسعه': 9,
    'عشر': 10,
    'عشره': 10,
    'عشرين': 20,
    'ثلاثين': 30,
    'اربعين': 40,
    'خمسين': 50,
    'ستين': 60,
    'سبعين': 70,
    'ثمانين': 80,
    'تسعين': 90,
    'نص': 0.5,
    'ربع': 0.25,
  };

  /// مقاييس الألفاظ: ألف = 1000، مية = 100، مليون = 1,000,000 —
  /// تصلح مركّبة (ثلاث مية) ومفردة (ميه) على حد سواء
  static const Map<String, double> _scales = {
    'الف': 1000,
    'الاف': 1000,
    'ميه': 100,
    'مئه': 100,
    'مائه': 100,
    'مليون': 1000000,
    'مليار': 1000000000,
  };

  /// ألفاظ مزدوجة قائمة بذاتها: الفين = 2000، ميتين = 200، مليونين = 2M
  static const Map<String, double> _duals = {
    'الفين': 2000,
    'الفان': 2000,
    'ميتين': 200,
    'مئتين': 200,
    'مائتين': 200,
    'مليونين': 2000000,
  };

  /// تطبيع كلمة عربية: أرقام عربية→ASCII، ة→ه، أإآ→ا، ى→ي، ؤ→و، ئ→ي، ء حذف
  static String _normalizeWord(String w) {
    var out = StringBuffer();
    for (final ch in w.runes) {
      final c = String.fromCharCode(ch);
      final ai = _arabicDigits.indexOf(c);
      if (ai >= 0) {
        out.write(ai);
        continue;
      }
      final pi = _persianDigits.indexOf(c);
      if (pi >= 0) {
        out.write(pi);
        continue;
      }
      switch (c) {
        case 'أ':
        case 'إ':
        case 'آ':
          out.write('ا');
          break;
        case 'ة':
          out.write('ه');
          break;
        case 'ى':
          out.write('ي');
          break;
        case 'ؤ':
          out.write('و');
          break;
        case 'ئ':
          out.write('ي');
          break;
        case 'ء':
          break;
        default:
          out.write(c);
      }
    }
    return out.toString();
  }

  /// تنظيف المبلغ المدخل يدوياً: فواصل الآلاف والفراغات العربية
  static String cleanNumeric(String input) {
    var s = input;
    for (final ch in _arabicDigits.runes) {
      final ai = _arabicDigits.indexOf(String.fromCharCode(ch));
      s = s.replaceAll(String.fromCharCode(ch), ai.toString());
    }
    for (final ch in _persianDigits.runes) {
      final pi = _persianDigits.indexOf(String.fromCharCode(ch));
      s = s.replaceAll(String.fromCharCode(ch), pi.toString());
    }
    return s.replaceAll(RegExp(r'[,\s٬،\u066C]'), '');
  }

  /// إزالة بادئات الربط (بال، ال، ب، لل، و) من كلمة ألفاظ —
  /// القص يقبل فقط إذا كان الباقي ألفاظاً معروفة حتى لا يفسد «واحد» و«ست»
  static String _stripPrefix(String w) {
    for (final p in ['بال', 'لل', 'ال', 'ب', 'و']) {
      if (w.startsWith(p) && w.length > p.length) {
        final rest = w.substring(p.length);
        if (_isKnownWord(rest)) return rest;
      }
    }
    return w;
  }

  static bool _isKnownWord(String w) => _units.containsKey(w) || _scales.containsKey(w) || _duals.containsKey(w);

  /// أول مبلغ مالي في النص بالوحدة الكبرى (ر.ي) — أو null إن لم يوجد
  static int? parseAmount(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;

    // ---------- 1) الأرقام المكتوبة (2000 / ٥٠٠٠ / 2,500) ----------
    var normalized = StringBuffer();
    for (final ch in text.runes) {
      final c = String.fromCharCode(ch);
      final ai = _arabicDigits.indexOf(c);
      if (ai >= 0) {
        normalized.write(ai);
        continue;
      }
      final pi = _persianDigits.indexOf(c);
      if (pi >= 0) {
        normalized.write(pi);
        continue;
      }
      normalized.write(c);
    }
    final digitMatches = RegExp(r'\d[\d,٬،\u066C\s]{0,11}\d|\d').allMatches(normalized.toString());
    // آخذ أكبر رقم متصل — «الكيلو بخمسة ألف واطلب 2000» يرجع 2000؟ لا:
    // القاعدة: أول رقم في النص هو المقصود (أوامر الزبون تبدأ بالمبلغ غالباً)،
    // والفواصل تُنظف قبل التحويل.
    for (final m in digitMatches) {
      final raw = m.group(0)!;
      final clean = raw.replaceAll(RegExp(r'[,\s٬،\u066C]'), '');
      final v = int.tryParse(clean);
      if (v != null && v > 0) return v;
    }

    // ---------- 2) الألفاظ العربية (بالفين / خمس ألف / ثلاث مية) ----------
    final tokens = text.split(RegExp(r'\s+')).map(_normalizeWord).toList();
    for (int i = 0; i < tokens.length; i++) {
      var t = _stripPrefix(_stripPunct(tokens[i]));
      if (t.isEmpty) continue;

      // ألفاظ مزدوجة: الفين، ميتين، مليونين…
      if (_duals.containsKey(t)) return _duals[t]!.round();

      // مركّب: مضاعِف + مقياس (خمس ألف، ثلاث مية، نص مليون)
      final mod = _units[t];
      if (mod != null) {
        // تخطَّ «و» الرابطة: «خمس واربعين ألف»
        int j = i + 1;
        if (j < tokens.length && _stripPunct(tokens[j]) == 'و') j++;
        if (j < tokens.length) {
          final scaleTok = _stripPrefix(_stripPunct(tokens[j]));
          final scale = _scales[scaleTok];
          if (scale != null) return (mod * scale).round();
        }
      }

      // مقياس مفرد: الف = 1000، ميه = 100، مليون…
      final scale = _scales[t];
      if (scale != null) return scale.round();
    }
    return null;
  }

  static String _stripPunct(String w) => w.replaceAll(RegExp(r'[^\w\u0600-\u06FF]'), '');

  /// هل يحمل النص أمراً قابلاً للتنفيذ؟ (لتفعيل زر «اكتشف الأمر»)
  static bool hasAmount(String text) => parseAmount(text) != null;
}
