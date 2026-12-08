// نسخة Flutter Web — إعادة تحميل كاملة للصفحة (تنظيف طبقة الرسم والذاكرة)
// package:web بدل dart:html المهجورة — آمنة عبر الاستيراد الشرطي فقط للويب
import 'package:web/web.dart' as web;

void webReloadPage() {
  web.window.location.reload();
}
