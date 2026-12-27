// ============================================================
// A2Z HORIZON — تفكيك مدخل «نطاق التوصيل» لبيانات مركبة الكابتن
// v16.46.5 (QA rider #3): القيمة بصيغة التوثيق «أمانة العاصمة — 15 كم»
// كانت تُسقط بصمت عند الحفظ؛ هذا الملف النقي (بلا تبعيات) يفكّكها
// ويُختبر وحده في test/rider_accept_role_v16_46_5_test.dart.
// ============================================================

/// تفكيك مدخل «نطاق التوصيل» بصيغته الموثقة «أمانة العاصمة — 15 كم» إلى
/// المنطقة (region) والقيمة الأساس (value = الأرقام + «كم» إن وُجدت) التي
/// يقبلها مسار الحفظ ويُحفظ بها الإعداد؛ مدخل بلا أي أرقام يُرجع null
/// (إدخال غير صالح يُرفض برسالة صريحة)، والفراغ قيمة فارغة صالحة (مسح مقصود).
({String region, String value})? parseRiderRangeInput(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return (region: '', value: '');
  final digits = RegExp(r'\d+').firstMatch(text)?.group(0) ?? '';
  if (digits.isEmpty) return null;
  final value = text.contains('كم') ? '$digits كم' : digits;
  var region = '';
  final parts = text.split(RegExp(r'\s*[-—–]\s*'));
  if (parts.length > 1) {
    final head = parts.first.trim();
    if (head.isNotEmpty && !RegExp(r'\d').hasMatch(head)) region = head;
  }
  return (region: region, value: value);
}
