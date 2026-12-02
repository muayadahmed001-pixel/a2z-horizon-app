// ============================================================
// A2Z HORIZON — معيار EMVCo QR (Merchant Presented Mode) — v16.9
//
// آلية التطبيقات المرجعية (جيب وكاش ONE): رمز الدفع للتاجر يُبنى
// بصيغة EMVCo MPM حتى يعمل مع أي قارئ/POS مستقبلي ويدعم بيانات
// التاجر داخل الرمز نفسه. مشفّر ومفكوك في Dart خالص (بلا حزم).
//
// البنية: سلسلة حقول {id}{len}{value} + CRC16-CCITT (tag 63).
// ============================================================

class EmvcoTag {
  final String id;
  final String value;
  const EmvcoTag(this.id, this.value);
}

class EmvcoQr {
  EmvcoQr._();

  /// بناء حمولة EMVCo MPM كاملة مع CRC
  /// [merchantName]/[merchantCity] تُقصّ إلى 25/15 حرفاً كحد أقصى للمعيار.
  static String buildMpm({
    required String merchantName,
    required String merchantCity,
    required String merchantAccount, // معرف التاجر (هاتف/رمز متجر)
    int? amountMinor, // null = رمز ديناميكي بلا مبلغ
    String currencyNumeric = '886', // YER — ISO 4217
    String countryCode = 'YE',
    String? additionalRef, // رقم الطلب/المرجع
  }) {
    final tags = <EmvcoTag>[
      const EmvcoTag('00', '01'), // Payload Format Indicator
      EmvcoTag('01', '12'), // Point of Initiation: 12 = reusable / 11 = one-time
      _merchantAccountInfo(merchantAccount),
      EmvcoTag('52', '5411'), // MCC: متجر تجزئة عام
      EmvcoTag('53', currencyNumeric),
      if (amountMinor != null && amountMinor > 0) EmvcoTag('54', (amountMinor / 100).toStringAsFixed(2)),
      EmvcoTag('58', countryCode),
      EmvcoTag('59', merchantName.trim().isEmpty ? 'A2Z Merchant' : merchantName.trim().substring(0, merchantName.trim().length > 25 ? 25 : merchantName.trim().length)),
      EmvcoTag('60', merchantCity.trim().isEmpty ? 'Sanaa' : merchantCity.trim().substring(0, merchantCity.trim().length > 15 ? 15 : merchantCity.trim().length)),
      if (additionalRef != null && additionalRef.trim().isNotEmpty) EmvcoTag('62', _nested('05', additionalRef.trim())),
    ];
    final body = tags.map(_encodeTag).join();
    return '$body${_encodeTag(EmvcoTag('63', _crc16(body)))}';
  }

  /// معلومات حساب التاجر — قالب A2Z: A000000A2Z0001 + الهاتف/المعرف
  static EmvcoTag _merchantAccountInfo(String account) {
    final gui = _encodeTag(const EmvcoTag('00', 'A000000A2Z0001'));
    final acc = _encodeTag(EmvcoTag('01', account));
    return EmvcoTag('26', '$gui$acc');
  }

  static String _nested(String id, String value) => _encodeTag(EmvcoTag(id, value));

  static String _encodeTag(EmvcoTag t) {
    final len = t.value.length.toString().padLeft(2, '0');
    return '${t.id}$len${t.value}';
  }

  /// CRC16-CCITT (0x1021، init 0xFFFF) — إلزامي في المعيار تحت 63
  static String _crc16(String s) {
    var crc = 0xFFFF;
    for (var i = 0; i < s.length; i++) {
      crc ^= s.codeUnitAt(i) << 8;
      for (var b = 0; b < 8; b++) {
        crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) & 0xFFFF : (crc << 1) & 0xFFFF;
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  /// هل النص حمولة EMVCo صالحة؟
  static bool looksLikeEmvco(String raw) {
    final t = parse(raw);
    return t != null;
  }

  /// تفكيك حمولة EMVCo — يعيد null إن لم تكن صالحة
  static Map<String, String>? parse(String raw) {
    final s = raw.trim();
    if (s.length < 10 || !RegExp(r'^[0-9]').hasMatch(s)) return null;
    final out = <String, String>{};
    var i = 0;
    try {
      while (i + 4 <= s.length) {
        final id = s.substring(i, i + 2);
        final len = int.parse(s.substring(i + 2, i + 4));
        if (i + 4 + len > s.length) return null;
        out[id] = s.substring(i + 4, i + 4 + len);
        i += 4 + len;
      }
    } catch (_) {
      return null;
    }
    if (i != s.length) return null;
    // تحقق CRC إن وُجد 63
    final crcTag = out['63'];
    if (crcTag != null) {
      final body = s.substring(0, s.length - 4);
      if (_crc16(body) != crcTag.toUpperCase()) return null;
    }
    return out;
  }

  /// قراءة معلومات التاجر من حمولة مفكوكة — لعرضها في الشاسر
  static ({String? name, String? city, String? account, double? amount, String? ref}) merchantInfo(Map<String, String> tags) {
    String? account;
    final accBlock = tags['26'];
    if (accBlock != null && accBlock.length >= 4) {
      // تفكيك الحقل المتداخل 26
      final nested = parseNested(accBlock);
      account = nested['01'];
    }
    double? amount;
    final a = tags['54'];
    if (a != null) amount = double.tryParse(a);
    String? ref;
    final r62 = tags['62'];
    if (r62 != null) {
      ref = parseNested(r62)['05'];
    }
    return (
      name: tags['59'],
      city: tags['60'],
      account: account,
      amount: amount,
      ref: ref,
    );
  }

  /// تفكيك حقل متداخل (نفس بنية {id}{len}{value})
  static Map<String, String> parseNested(String block) {
    final out = <String, String>{};
    var i = 0;
    while (i + 4 <= block.length) {
      final id = block.substring(i, i + 2);
      final len = int.tryParse(block.substring(i + 2, i + 4)) ?? 0;
      if (i + 4 + len > block.length) break;
      out[id] = block.substring(i + 4, i + 4 + len);
      i += 4 + len;
    }
    return out;
  }
}
