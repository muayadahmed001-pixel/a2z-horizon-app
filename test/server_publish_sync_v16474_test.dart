// ============================================================
// A2Z HORIZON — اختبارات نشر المنتج ومزامنة الكتالوج (v16.47.4)
// بلاغ العميل ٠١/٠١: الكاشير بلا متجر ولا منتجات + الإعلانات بلا متجر.
// هذه الوحدة تثبّت أدوات التحويل الأساسية في سلسلة الإصلاح:
//  • variantKey: مطابقة بناء الخادم (JSON.stringify بترتيب هجائي).
//  • ServerCatalogSync.localId: cuid → معرف صحيح محلي ثابت.
//  • ServerCatalogSync.money: نص عشري خادمي → وحدات مئة محلية.
// ============================================================
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/data/server_catalog_sync.dart';
import 'package:a2z_horizon/data/server_product_publish.dart';

void main() {
  group('ServerProductPublish.variantKeyForTest — مطابقة مفتاح الخادم', () {
    test('المفاتيح تُرتَّب هجائياً مهما كان ترتيب الإدخال', () {
      expect(
        ServerProductPublish.variantKeyForTest({'b': '2', 'a': '1'}),
        '{"a":"1","b":"2"}',
        reason: 'الخادم يبني variantKey بـ JSON.stringify على ترتيب الإرسال؛ '
            'الإرسال مرتّب هجائياً دائماً كي يتطابق المفتاح في الكميات والتسعير',
      );
    });

    test('خيارات عربية دون أي تهريب — كما يفعل JSON.stringify في JS', () {
      expect(
        ServerProductPublish.variantKeyForTest({'اللون': 'أحمر'}),
        '{"اللون":"أحمر"}',
        reason: 'Dart jsonEncode لا يهرّب العربية كما JS — المفتاحان يتطابقان',
      );
    });

    test('خريطة فارغة لمفتاح فارغ', () {
      expect(ServerProductPublish.variantKeyForTest({}), '{}');
    });
  });

  group('ServerCatalogSync.localId — cuid الخادم إلى معرف محلي', () {
    test('معرف رقمي يمر كما هو', () {
      expect(ServerCatalogSync.localId('123'), 123);
    });

    test('cuid يتحول لثابت موجب ومستقر عبر الاستدعاءات', () {
      final a = ServerCatalogSync.localId('clx1abc123def456ghi');
      final b = ServerCatalogSync.localId('clx1abc123def456ghi');
      expect(a, b, reason: 'نفس cuid يجب أن يعطي نفس المعرف المحلي دائماً');
      expect(a, greaterThan(0));
      expect(
        a,
        isNot(ServerCatalogSync.localId('clx1abc123def456ghj')),
        reason: 'cuid مختلف يعطي معرفاً مختلفاً',
      );
    });
  });

  group('ServerCatalogSync.money — نص عشري خادمي إلى وحدات مئة', () {
    test('750.00 ريال = 75000 هللة', () {
      expect(ServerCatalogSync.money('750.00'), 75000);
    });

    test('5.5 = 550 — كسر العملات غير الصفرية محفوظ', () {
      expect(ServerCatalogSync.money('5.5'), 550);
    });

    test('null وفراغ وسالب = صفر', () {
      expect(ServerCatalogSync.money(null), 0);
      expect(ServerCatalogSync.money(''), 0);
      expect(ServerCatalogSync.money('-5'), 0);
    });
  });
}
