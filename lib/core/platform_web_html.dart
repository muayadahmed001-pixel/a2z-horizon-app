// نسخة Flutter Web — إعادة تحميل كاملة للصفحة (تنظيف طبقة الرسم والذاكرة)
// package:web بدل dart:html المهجورة — آمنة عبر الاستيراد الشرطي فقط للويب
import 'package:web/web.dart' as web;

void webReloadPage() {
  // v16.47.2 (تقرير وكلاء الاختبار ٢٠٢٦/١٢/٢٩): كان location.reload()
  // يُستدعى على إطارٍ مرسوم جزئياً بعد تصفير الجلسة (خلل الإطار اليتيم
  // v16.9.19) فتجهض Chromium التنقل وتنتهي الصفحة إلى about:blank.
  // replace() يفتح تنقلاً جديداً كاملاً بذات عنوان التطبيق — لا يعتمد على
  // حالة الإطار الحالية، ويُقلع نظيفاً بشاشة الدخول كما في v16.9.19.
  web.window.location.replace(web.window.location.href);
}
