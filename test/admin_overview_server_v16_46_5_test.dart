// ============================================================
// A2Z HORIZON — اختبار KPI مركز القيادة من الخادم (v16.46.5)
// توجيه المالك: «ما يجب التحقق من الخادم يجب التحقق من الخادم» — كانت
// بطاقات الأرقام تُبنى من sqlite الجهاز (QA r2: 13 مستخدماً محلياً مقابل
// 9 على الخادم). الدوال النقية في app_state.dart هي الجسر، وهذا الاختبار
// يثبّت عقد الحقول حرفياً كما يعيدها معالج الخادم:
//   src/app/api/admin/[action]/route.ts · action 'overview'
//   (return ok({...}) — ok() يبسط الحقول في أعلى جسم الاستجابة).
// ApiClient عميل وحيد يضرب الشبكة — لذلك يُختبر التحليل/الدمج/السقوط
// كدوال نقية، لا الطلب نفسه.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/data/models.dart';

/// عينة مطابقة حرفياً لشكل إرجاع معالج الخادم 'overview' (أرقام QA:
/// 9 مستخدمين/2 متجرين/0 طلبات على الخادم مقابل 13/8/4 محلياً).
const Map<String, dynamic> kServerOverviewFixture = {
  'ok': true,
  'usersTotal': 9,
  'usersNewToday': 2,
  'kyc': {'PENDING': 1, 'SUBMITTED': 2, 'VERIFIED': 5, 'REJECTED': 1},
  'storesTotal': 2,
  'storesActive': 1,
  'ordersToday': 0,
  'ordersTotal': 0,
  'entriesToday': 4,
  'entriesTotal': 12,
  'todayVolumeUsd': '130.45',
  'lastEntry': {
    'entryNumber': 'JE-20261227-000004',
    'operation': 'إيداع نقدي',
    'createdAt': '2026-12-27T10:00:00.000Z',
  },
  'recentEntries': <Map<String, dynamic>>[
    {
      'id': 'cktx8h2qw0000z1a2b3c4d5e',
      'entryNumber': 'JE-20261227-000004',
      'operation': 'إيداع نقدي',
      'description': 'إيداع نقدي عبر وكيل التغذية',
      'amountFrom': '500.00',
      'currencyFrom': 'YER',
      'amountTo': '500.00',
      'currencyTo': 'YER',
      'crossBorder': false,
      'linesCount': 4,
      'createdAt': '2026-12-27T10:00:00.000Z',
    },
  ],
  'checks': <Map<String, dynamic>>[
    {'id': 1, 'name': 'تصفير المقاصة (1103)', 'passed': true, 'details': 'رصيد المقاصة صفر لكل عملة (1 عملة)'},
  ],
  'systemHalted': false,
  'haltReason': null,
};

/// بيانات الجهاز كما كانت قبل الإصلاح (sqlite: 13 مستخدماً/8 متاجر/4 طلبات).
AdminOverviewData _localFixture() => AdminOverviewData(
      usersTotal: 13,
      usersNewToday: 5,
      kyc: const {'VERIFIED': 11, 'SUBMITTED': 0, 'PENDING': 1, 'REJECTED': 1},
      storesTotal: 8,
      storesActive: 7,
      ordersToday: 4,
      ordersTotal: 4,
      entriesToday: 4,
      entriesTotal: 4,
      todayVolumeUsd: 130037.0,
      lastEntry: null,
      recentEntries: const [],
      checks: [
        AdminCheck(id: 2, name: 'مطابقة أمانة العملاء (2101 = جيوب 1–3)', passed: false, details: 'فرق في جيوب العملاء — راجع شاشة المطابقة'),
      ],
      systemHalted: false,
      haltReason: null,
    );

void main() {
  group('تحليل استجابة /admin/overview (عقد الحقول)', () {
    test('العينة تحمل حقول معالج الخادم حرفياً — قفل انجراف العقد', () {
      // ok() يبسط: {ok:true, ...بيانات overview} — 15 مفتاحاً لا غير
      expect(kServerOverviewFixture.keys.toSet(), {
        'ok',
        'usersTotal',
        'usersNewToday',
        'kyc',
        'storesTotal',
        'storesActive',
        'ordersToday',
        'ordersTotal',
        'entriesToday',
        'entriesTotal',
        'todayVolumeUsd',
        'lastEntry',
        'recentEntries',
        'checks',
        'systemHalted',
        'haltReason',
      });
    });

    test('يحلّ كل الأرقام + مجموعات KYC + حجم اليوم (نص toFixed على الخادم)', () {
      final k = parseAdminOverviewServerKpis(kServerOverviewFixture);
      expect(k, isNotNull);
      expect(k!.usersTotal, 9);
      expect(k.usersNewToday, 2);
      expect(k.kyc, {'PENDING': 1, 'SUBMITTED': 2, 'VERIFIED': 5, 'REJECTED': 1});
      expect(k.storesTotal, 2);
      expect(k.storesActive, 1);
      expect(k.ordersToday, 0);
      expect(k.ordersTotal, 0);
      expect(k.entriesToday, 4);
      expect(k.entriesTotal, 12);
      expect(k.todayVolumeUsd, 130.45);
    });

    test('السقوط: استجابة null (أوفلاين/403/404) → null → أرقام الجهاز', () {
      expect(parseAdminOverviewServerKpis(null), isNull);
    });

    test('السقوط: استجابة بلا أحد الأركان (usersTotal/entriesTotal…) → null', () {
      final noUsers = Map<String, dynamic>.from(kServerOverviewFixture)..remove('usersTotal');
      expect(parseAdminOverviewServerKpis(noUsers), isNull);
      final noEntries = Map<String, dynamic>.from(kServerOverviewFixture)..remove('entriesTotal');
      expect(parseAdminOverviewServerKpis(noEntries), isNull);
      final noStores = Map<String, dynamic>.from(kServerOverviewFixture)..remove('storesTotal');
      expect(parseAdminOverviewServerKpis(noStores), isNull);
    });

    test('todayVolumeUsd رقماً (لا نصاً) يُقبل كذلك — تحليل متسامح', () {
      final numeric = Map<String, dynamic>.from(kServerOverviewFixture)..['todayVolumeUsd'] = 99.5;
      expect(parseAdminOverviewServerKpis(numeric)!.todayVolumeUsd, 99.5);
    });

    test('kyc ليست خريطة → null في الدمج يُبقى توزيع الجهاز', () {
      final broken = Map<String, dynamic>.from(kServerOverviewFixture)..['kyc'] = 'oops';
      final k = parseAdminOverviewServerKpis(broken);
      expect(k, isNotNull);
      expect(k!.kyc, isNull);
      final merged = applyServerOverviewKpis(_localFixture(), k);
      expect(merged.kyc['VERIFIED'], 11);
    });
  });

  group('الدمج: الخادم أولاً والجهاز احتياط', () {
    test('أرقام الخادم تحل محل أرقام الجهاز (QA: 9/2/0 بدل 13/8/4)', () {
      final merged = applyServerOverviewKpis(
        _localFixture(),
        parseAdminOverviewServerKpis(kServerOverviewFixture),
      );
      expect(merged.usersTotal, 9);
      expect(merged.usersNewToday, 2);
      expect(merged.storesTotal, 2);
      expect(merged.storesActive, 1);
      expect(merged.ordersToday, 0);
      expect(merged.ordersTotal, 0);
      expect(merged.entriesToday, 4);
      expect(merged.entriesTotal, 12);
      expect(merged.todayVolumeUsd, 130.45);
      expect(merged.kyc['VERIFIED'], 5);
      expect(merged.kyc['REJECTED'], 1);
    });

    test('القوائم والفحوص وحالة التوقف تبقى من الجهاز (حدود هذه الدورة)', () {
      final local = _localFixture();
      final merged = applyServerOverviewKpis(
        local,
        parseAdminOverviewServerKpis(kServerOverviewFixture),
      );
      expect(merged.checks, same(local.checks));
      expect(merged.recentEntries, same(local.recentEntries));
      expect(merged.lastEntry, local.lastEntry);
      expect(merged.systemHalted, local.systemHalted);
      expect(merged.haltReason, local.haltReason);
    });

    test('بلا بيانات خادم → بيانات الجهاز كما هي (نفس الكائن — لا شيء يُكسر محلياً)', () {
      final local = _localFixture();
      expect(applyServerOverviewKpis(local, null), same(local));
    });

    test('خريطة فارغة (شكل غريب) → null → احتياط الجهاز', () {
      expect(parseAdminOverviewServerKpis(const <String, dynamic>{}), isNull);
      final local = _localFixture();
      expect(applyServerOverviewKpis(local, parseAdminOverviewServerKpis(const <String, dynamic>{})), same(local));
    });
  });
}
