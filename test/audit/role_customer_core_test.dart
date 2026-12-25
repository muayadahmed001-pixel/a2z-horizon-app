// ============================================================
// تدقيق دور العميل — الجولة الأساسية (المال والتسوق) على التطبيق الحقيقي
// كل تحقق بثلاثة أدلة: نص/عنصر على الشاشة، صف القاعدة بـ SQL، وخلو auditErrors.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:a2z_horizon/core/format.dart';
import 'package:a2z_horizon/data/models.dart' show Store;
import 'package:a2z_horizon/data/engine_orders.dart' as eo;
import 'package:a2z_horizon/ui/common/premium.dart' show PremiumNavBar;

import 'package:a2z_horizon/ui/common/widgets.dart' as cw;
import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart' as co;
import 'package:a2z_horizon/ui/customer/customer_exchange_gift_view.dart'
    as gift;
import 'package:a2z_horizon/ui/customer/customer_favorites_page.dart' as favp;
import 'package:a2z_horizon/ui/customer/customer_life_pages.dart' as life;
import 'package:a2z_horizon/ui/customer/customer_market.dart' as mk;
import 'package:a2z_horizon/ui/customer/customer_order_tracking_view.dart'
    as trk;
import 'package:a2z_horizon/ui/customer/customer_services_view.dart' as svc;
import 'package:a2z_horizon/ui/customer/customer_settings_view.dart' as stg;
import 'package:a2z_horizon/ui/customer/customer_store_details_view.dart' as sd;
import 'package:a2z_horizon/ui/customer/customer_topup_hub_view.dart' as top;
import 'package:a2z_horizon/ui/customer/customer_wallet_pages.dart' as wp;
import 'package:a2z_horizon/ui/customer/store_chat_page.dart' as chat;
import 'package:a2z_horizon/ui/notifications_screen.dart' as notif;

import 'harness.dart';

const int uid = 2;

Future<void> snap(WidgetTester t, String name) async {
  final f = await shot(t, name);
  debugPrint('SHOT ${f.path} ${f.lengthSync()}B');
  for (final l in layoutAudit(t)) {
    debugPrint('LAYOUT[$name]: $l');
  }
}

String short(String s, [int n = 260]) =>
    s.length <= n ? s : '${s.substring(0, n)}…';

List<String> pagesOn(WidgetTester t) => [
  for (final (n, f) in <(String, Finder)>[
    ('Settings', find.byType(stg.CustomerSettingsView)),
    ('Notifications', find.byType(notif.NotificationsScreen)),
    ('Services', find.byType(svc.CustomerServicesView)),
    ('Gift', find.byType(gift.CustomerGiftEidiyaScreen)),
    ('Topup', find.byType(top.CustomerTopupHubView)),
    ('Bills', find.byType(life.BillsPage)),
    ('Family', find.byType(life.FamilyPage)),
    ('Metals', find.byType(wp.MetalsPage)),
    ('Rewards', find.byType(wp.RewardsPage)),
    ('Ledger', find.byType(wp.LedgerPage)),
    ('Account', find.byType(wp.AccountPage)),
    ('Store', find.byType(sd.CustomerStoreDetailsView)),
    ('Checkout', find.byType(co.CustomerCheckoutView)),
    ('Favorites', find.byType(favp.CustomerFavoritesPage)),
    ('Chat', find.byType(chat.StoreChatPage)),
    ('Tracking', find.byType(trk.CustomerOrderTrackingView)),
  ])
    if (f.evaluate().isNotEmpty) n,
];

/// أوراق/حواريات مفتوحة فوق الشاشة (زر قد يفتح ورقة سفلية أو حواراً لا صفحة)
List<String> overlaysOn(WidgetTester t) => [
  if (find.byType(BottomSheet).evaluate().isNotEmpty) 'BottomSheet',
  if (find.byType(Dialog).evaluate().isNotEmpty) 'Dialog',
];

Future<List<Map<String, Object?>>> cartRows(
  AuditDevice d, [
  int u = uid,
]) => d.raw(
  'SELECT ci.id, ci.productId, ci.qty, ci.variantId, p.price, p.stock, p.name FROM cart_items ci '
  'JOIN products p ON p.id = ci.productId WHERE ci.userId = ? ORDER BY ci.id',
  [u],
);

Future<int> pocket(AuditDevice d, [int u = uid]) async =>
    ((await d.raw(
          "SELECT balance FROM pockets WHERE userId = ? AND currency = 'YER' ORDER BY number LIMIT 1",
          [u],
        )).first['balance']
        as int);

/// حَكَم مستقل: المجموع + الخصم + أجرة التوصيل من صفوف القاعدة فقط
Future<Map<String, int>> oracle(
  AuditDevice d, {
  int u = uid,
  String coupon = '',
}) async {
  final rows = await cartRows(d, u);
  var sum = 0;
  for (final r in rows) {
    sum += (r['qty'] as int) * (r['price'] as int);
  }
  final sid =
      (await d.raw(
            'SELECT p.storeId FROM cart_items ci JOIN products p ON p.id = ci.productId WHERE ci.userId = ? LIMIT 1',
            [u],
          )).first['storeId']
          as int;
  final st = (await d.one('stores', where: 'id = ?', whereArgs: [sid]))!;
  final feeSetting = int.parse(
    ((await d.one('settings', where: "key = 'delivery_fee'"))!['value'])
        as String,
  );
  var discount = 0;
  if (coupon.isNotEmpty) {
    final c = (await d.one('coupons', where: 'code = ?', whereArgs: [coupon]))!;
    if (sum >= ((c['minOrder'] ?? 0) as int)) {
      var x = (sum * ((c['discountPercent'] ?? 0) as num) / 100).round();
      final mx = (c['maxDiscount'] ?? 0) as int;
      if (mx > 0 && x > mx) x = mx;
      discount = x;
    }
  }
  final minFree = (st['minFreeDelivery'] ?? 0) as int;
  final fee = (minFree > 0 && (sum - discount) >= minFree) ? 0 : feeSetting;
  return {
    'sum': sum,
    'discount': discount,
    'fee': fee,
    'total': sum - discount,
    'grand': sum - discount + fee,
  };
}

Future<void> goMarket(WidgetTester t) async {
  await goHome(t);
  await tapAt(t, find.text('السوق').first);
  expect(find.byType(mk.MarketScreen), findsOneWidget);
}

/// v16.50 (طلب العميل): الأنشطة هي التبويب الأول — بعد التشغيل نصل
/// للرئيسية بسحب PageView جهة اليمين (في RTL الصفحة التالية على اليسار)
/// v16.52: الشريط الموحد صار في كل التبويبات — اكتشاف الرئيسية يكون
/// بموضع التبويب (currentIndex == 1) وليس بوجود الشريط فقط
Future<void> goHome(WidgetTester t) async {
  final navs = find.byType(cw.A2ZBottomNav).evaluate();
  if (navs.isNotEmpty) {
    final nav = navs.first.widget as cw.A2ZBottomNav;
    if (nav.currentIndex == 1) return; // في الرئيسية أصلاً
  }
  await t.drag(find.byType(PageView).first, const Offset(420, 0));
  await t.pump(const Duration(milliseconds: 380));
  await rest(t, rounds: 8);
  expect(
    find.byType(cw.A2ZBottomNav),
    findsOneWidget,
    reason: 'السحب من الأنشطة يصل إلى الرئيسية',
  );
}

Future<void> openStore(WidgetTester t, String name) async {
  await tapAt(t, find.text(name).first);
  await rest(t, rounds: 10);
  expect(
    find.byType(sd.CustomerStoreDetailsView),
    findsOneWidget,
    reason: 'فتح صفحة المتجر من السوق',
  );
}

Future<void> openCheckout(WidgetTester t) async {
  await tapAt(t, find.text('عرض السلة وإتمام الطلب').first);
  await rest(t, rounds: 10);
  expect(find.byType(co.CustomerCheckoutView), findsOneWidget);
}

Finder stepBtn(IconData i) =>
    find.ancestor(of: find.byIcon(i), matching: find.byType(InkWell)).first;

/// استدعاء قد يفشل: يعيد الخطأ نفسه (أو null عند النجاح) بدل رميه —
/// داخل runAsync لا يلتقط try/catch الخارجي خطأ القاعدة دائماً
Future<Object?> fails(Future<Object?> Function() call) =>
    call().then<Object?>((_) => null, onError: (Object e) => e);

/// يلتقط نصّ توست عابراً (يختفي بعد ≈2.8 ثانية) خلال ثوانٍ قليلة
Future<String> catchToast(WidgetTester t, String part) async {
  for (var i = 0; i < 12; i++) {
    for (final e in find.byType(Text).evaluate()) {
      final s = (e.widget as Text).data ?? '';
      if (s.contains(part)) return s;
    }
    await rest(t, rounds: 1);
  }
  return '';
}

/// صفحة المتجر قائمة شرائح تُبنى كسراً: نصّ في أسفل الصفحة لا يدخل الشجرة
/// حتى يُمرَّر إليه. يعيد true إن وُجد النص (أصلاً أو بعد التمرير).
Future<bool> revealStoreText(WidgetTester t, String text) async {
  final f = find.text(text);
  if (f.evaluate().isNotEmpty) return true;
  final sc = find
      .descendant(
        of: find.byType(sd.CustomerStoreDetailsView),
        matching: find.byType(Scrollable),
      )
      .first;
  for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
    await t.drag(sc, const Offset(0, -260));
    await t.pump(const Duration(milliseconds: 120));
  }
  return f.evaluate().isNotEmpty;
}

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('C1 الرئيسية: ضغط كل عنصر ظاهر + الإشعارات', (t) async {
    final restore = installErrorRecorder();
    final d = (await t.runAsync(() => bootDevice(id: 'c1', role: 'CLIENT')))!;
    addTearDown(d.dispose);
    await pumpApp(t, d);
    // v16.50: الأنشطة أول تبويب — الوصول إلى الرئيسية بالسحب
    await goHome(t);
    expect(d.app.me?.id, uid);
    await snap(t, 'customer_home_default');
    final fp0 = await t.runAsync(d.fingerprint);
    // الحَكَم المستقل: رصيد جيب العملة من القاعدة — الشاشة يجب أن تعرض واحداً
    // من أرصدة جيوب العملة المختارة (لا نصوص الشاشة كلها: تظهر عناصر مؤجَّلة
    // ويShiftر التمرير موضع البطاقة بين القراءتين)
    Future<Set<String>> amounts(String cur) async =>
        (await d.raw(
              'SELECT balance FROM pockets WHERE userId = ? AND currency = ?',
              [uid, cur],
            ))
            .map(
              (r) => Money.fmt(r['balance'] as int, withSymbol: true, cur: cur),
            )
            .toSet();
    Future<void> showsOneOf(String cur, String why) async {
      final set = await amounts(cur);
      expect(
        set.where((s) => find.text(s).evaluate().isNotEmpty),
        isNotEmpty,
        reason: why,
      );
    }

    await showsOneOf('YER', 'البطاقة تعرض رصيد جيب الريال');
    await tapAt(t, find.text('SAR').first);
    await showsOneOf('SAR', 'شريحة العملة تعرض رصيد جيب تلك العملة');
    expect(
      await t.runAsync(d.fingerprint),
      fp0,
      reason: 'تبديل العرض لا يغيّر القاعدة',
    );
    await tapAt(t, find.text('YER-N').first);
    await showsOneOf('YER', 'العودة إلى الريال تعيد رصيده');
    expect(d.app.activePocketCurrency, 'YER');

    // الرأس: الإشعارات
    final unreadBefore = await d.count(
      'notifications',
      where: 'userId = ? AND read = 0',
      whereArgs: [uid],
    );
    expect(unreadBefore, greaterThan(0));
    await tapAt(t, find.byTooltip('الإشعارات').first);
    expect(find.byType(notif.NotificationsScreen), findsOneWidget);
    expect(find.text('تعليم الكل مقروءاً'), findsOneWidget);
    await snap(t, 'customer_notifications_list');
    await tapAt(t, find.text('تعليم الكل مقروءاً').first);
    expect(find.text('تم تعليم كل الإشعارات مقروءة'), findsOneWidget);
    expect(
      await d.count(
        'notifications',
        where: 'userId = ? AND read = 0',
        whereArgs: [uid],
      ),
      0,
      reason: 'القاعدة: كل إشعارات العميل مقروءة',
    );
    expect(
      await d.count(
        'notifications',
        where: 'userId <> ? AND read = 0',
        whereArgs: [uid],
      ),
      greaterThan(0),
      reason: 'إشعارات الآخرين لا تُمس',
    );
    await back(t);
    expect(find.byType(notif.NotificationsScreen), findsNothing);

    // الرأس: الإعدادات + الثيم
    await tapAt(t, find.byTooltip('الإعدادات').first);
    expect(find.byType(stg.CustomerSettingsView), findsOneWidget);
    await snap(t, 'customer_settings');
    expect(visibleText(t), contains('زياد الأفق'));
    await back(t);
    final night0 = d.app.isNight;
    final themeBtn = find.byWidgetPredicate(
      (w) =>
          w is IconButton &&
          (w.tooltip == 'الوضع الليلي' || w.tooltip == 'الوضع الفاتح'),
    );
    expect(themeBtn, findsOneWidget, reason: 'زر الثيم موجود في الرأس');
    await tapAt(t, themeBtn.first);
    expect(d.app.isNight, isNot(night0), reason: 'زر الثيم يبدّل الوضع الليلي');
    await tapAt(t, themeBtn.first);
    expect(d.app.isNight, night0);

    // كل عناصر الرئيسية: ماذا يفتح / هل يغيّر شيئاً / هل يعيد زر الرجوع إلى الرئيسية
    const controls = [
      'تغذية الحساب',
      'إهداء',
      'استرداد',
      'المزيد',
      'الشحن والسداد',
      'شبكات الواي فاي',
      'شحن التطبيقات',
      'الذهب والفضة',
      'الإحالة والمكافآت',
      'الحساب العائلي',
      'امسح وادفع',
      'عرض القيود ←',
      'الكل',
    ];
    // حَكَم «لا صفحة مفتوحة» لا يعتمد على موضع التمرير: عنوان «خدمات المنصة»
    // يخرج من الشجرة عند تمرير القائمة الطويلة (تُبنى كسولاً) فليس دليلاً
    final baseScaffolds = find.byType(Scaffold).evaluate().length;
    bool closed() =>
        pagesOn(t).isEmpty &&
        overlaysOn(t).isEmpty &&
        find.byType(Scaffold).evaluate().length <= baseScaffolds;
    var i = 0;
    for (final c in controls) {
      i++;
      final before = await t.runAsync(d.fingerprint);
      // القائمة تُبنى كسولاً: عنصر أسفل الصفحة («الكل» في قسم التنبيهات) لا
      // يدخل الشجرة قبل التمرير إليه
      expect(
        await revealPageText(t, c),
        isTrue,
        reason: '«$c» موجود في الرئيسية',
      );
      await tapAt(t, find.text(c).first);
      await rest(t, rounds: 6);
      final opened = [
        ...pagesOn(t),
        ...overlaysOn(t),
        if (find.byType(Scaffold).evaluate().length > baseScaffolds)
          'Scaffold+',
      ];
      final txt = visibleText(t);
      debugPrint('CONTROL «$c» -> opened=$opened text=${short(txt, 200)}');
      await snap(t, 'customer_home_action_$i');
      if (c == 'شبكات الواي فاي') {
        final filter = find.text('تصفية حسب نوع الخدمة');
        expect(filter, findsOneWidget, reason: 'فلتر فواتير مضغوط وواضح');
        await tapAt(t, find.byType(DropdownButtonFormField<String>).first);
        await rest(t, rounds: 2);
        expect(
          find.text('مياه'),
          findsWidgets,
          reason: 'خيارات الفئات متاحة داخل القائمة',
        );
        await tapAt(t, find.text('مياه').last);
        await rest(t, rounds: 3);
        expect(
          t
              .widget<DropdownButtonFormField<String>>(
                find.byType(DropdownButtonFormField<String>).first,
              )
              .initialValue,
          'مياه',
          reason: 'اختيار الفئة يطبق على شاشة الفواتير',
        );
      }
      // v16.50: الرجوع يغلق ما فُتح فقط (صفحة/ورقة) — رجوع إضافي فوق جذر
      // البوابة يُفعّل PopScope فينتقل إلى التبويب الأول (الأنشطة) بلا داعٍ
      for (var b = 0;
          b < 3 &&
              (pagesOn(t).isNotEmpty ||
                  overlaysOn(t).isNotEmpty ||
                  find.byType(Scaffold).evaluate().length > baseScaffolds);
          b++) {
        await back(t);
      }
      final changed = await t.runAsync(d.fingerprint) != before;
      debugPrint('CONTROL «$c» -> closed=${closed()} dbChanged=$changed');
      expect(opened, isNotEmpty, reason: '«$c» يفتح شاشة/ورقة');
      expect(
        closed(),
        isTrue,
        reason: '«$c»: زر الرجوع يعيد إلى الرئيسية بلا صفحة أو ورقة مفتوحة',
      );
    }
    // السجل المالي من الرئيسية
    await tapAt(t, find.text('عرض القيود ←').first);
    expect(find.byType(wp.LedgerPage), findsOneWidget);
    await snap(t, 'customer_wallet_ledger');
    await back(t);

    // شريط التنقل: الأنشطة
    await tapAt(t, find.text('الأنشطة').first);
    await rest(t, rounds: 8);
    expect(
      find.textContaining('ORD-1003'),
      findsWidgets,
      reason: 'طلبات العميل نفسه في الأنشطة',
    );
    expect(
      visibleText(t),
      isNot(contains('سارة العمري')),
      reason: 'سجل القيود لا يعرض قيود مستخدم آخر',
    );
    await snap(t, 'customer_activities_orders');
    // v16.52 (طلب العميل): الشريط السفلي الموحد في كل التبويبات — شريط
    // إجراءات الأنشطة القديم (السجل المالي/المعادن/المكافآت/حسابي) حُذف،
    // وبطاقات الإجراءات (انضم بنشاطك/دخول الفريق/شبكة واي فاي/شركة توصيل)
    // أصبحت في أعلى صفحة الأنشطة نفسها
    await tapAt(t, find.text('الرئيسية').first);
    await rest(t, rounds: 8);
    expect(
      (find.byType(cw.A2ZBottomNav).evaluate().first.widget
              as cw.A2ZBottomNav)
          .currentIndex,
      1,
      reason: 'زر الرئيسية من الأنشطة يصل للرئيسية',
    );
    await snap(t, 'customer_activities_home_via_nav');
    await tapAt(t, find.text('الأنشطة').first);
    await rest(t, rounds: 8);
    for (final card in [
      'انضم بنشاطك',
      'دخول الفريق',
      'سجّل شبكة واي فاي',
      'سجّل غرفة توصيل',
    ]) {
      expect(
        find.text(card),
        findsWidgets,
        reason: '«$card» ظاهر في صفحة الأنشطة (بالبطاقات العلوية)',
      );
    }
    await snap(t, 'customer_activities_cards_on_top');
    // v16.50 (طلب العميل): الأنشطة هي الأولى الآن — زر «تسوق الآن» فيها
    // يفتح السوق، والرجوع من السوق يعيد إليها
    await tapAt(t, find.text('تسوق الآن').first);
    await rest(t, rounds: 8);
    expect(find.byType(mk.MarketScreen), findsOneWidget);
    await back(t);
    await rest(t, rounds: 12);
    expect(
      find.byType(mk.MarketScreen),
      findsNothing,
      reason: 'الرجوع من السوق يغادر السوق',
    );
    expect(
      find.text('تسوق الآن'),
      findsWidgets,
      reason: 'الرجوع من السوق يعيد إلى الأنشطة (التبويب الأول)',
    );
    await snap(t, 'customer_back_to_activities');

    restore();
    expect(auditErrors, isEmpty);
    expect(callFailures, isEmpty, reason: 'كل ضغطة/إدخال وصلت إلى هدفها');
  });

  testWidgets('C2 السوق والمتجر: المفضلة + متدرج السلة + حد المخزون', (
    t,
  ) async {
    final restore = installErrorRecorder();
    final d = (await t.runAsync(() => bootDevice(id: 'c2', role: 'CLIENT')))!;
    addTearDown(d.dispose);
    await pumpApp(t, d);
    final firstProduct = (await d.raw(
      'SELECT id, name FROM products ORDER BY id LIMIT 1',
    )).first;
    await d.io(
      () => d.db.insert('favorites', {
        'userId': uid,
        'kind': 'PRODUCT',
        'refId': firstProduct['id'],
        'createdAt': DateTime.now().toIso8601String(),
      }),
    );
    await goMarket(t);
    await snap(t, 'customer_market_browse');
    expect(
      find.text('♥'),
      findsWidgets,
      reason: 'قلب مفضلة مزروع في القاعدة يظهر ممتلئاً',
    );
    await enterText(t, find.byType(TextField).first, 'شاورما');
    await rest(t, rounds: 6);
    expect(find.textContaining('شاورما'), findsWidgets);
    await snap(t, 'customer_market_search');
    await enterText(t, find.byType(TextField).first, '');

    // قلب منتج في السوق
    final favs0 = await d.count(
      'favorites',
      where: 'userId = ?',
      whereArgs: [uid],
    );
    await tapAt(t, find.text('♡').first);
    await rest(t, rounds: 6);
    expect(
      await d.count(
        'favorites',
        where: "userId = ? AND kind = 'PRODUCT'",
        whereArgs: [uid],
      ),
      favs0 + 1,
    );
    final favRow = (await d.raw(
      "SELECT refId FROM favorites WHERE userId = ? AND kind='PRODUCT' ORDER BY id DESC LIMIT 1",
      [uid],
    )).first;
    // محاكاة إعادة تشغيل: إعلام الحالة وإعادة قراءة القاعدة
    d.app.notifyListeners();
    await rest(t, rounds: 6);
    expect(
      await d.count(
        'favorites',
        where: 'userId = ? AND refId = ?',
        whereArgs: [uid, favRow['refId']],
      ),
      1,
    );
    expect(find.text('♥'), findsWidgets);
    // سحب للتحديث
    await t.drag(
      find
          .descendant(
            of: find.byType(mk.MarketScreen),
            matching: find.byType(RefreshIndicator),
          )
          .first,
      const Offset(0, 320),
    );
    await rest(t, rounds: 10);
    expect(
      await d.count('favorites', where: 'userId = ?', whereArgs: [uid]),
      favs0 + 1,
      reason: 'التحديث يحفظ المفضلة',
    );
    // عزل المستخدمين
    expect(await d.count('favorites', where: 'userId = ?', whereArgs: [4]), 0);
    expect((await t.runAsync(() => d.app.repo.favorites(4))), isEmpty);

    // صفحة المفضلة
    await tapAt(t, find.text('المفضلة').first);
    expect(find.byType(favp.CustomerFavoritesPage), findsOneWidget);
    await snap(t, 'customer_favorites_page');
    await back(t);

    // المتجر
    final storeId =
        ((await d.one('stores', where: "name = 'مطعم الأفق'"))!)['id'] as int;
    await openStore(t, 'مطعم الأفق');
    await snap(t, 'customer_store_details');
    // أجرة التوصيل الظاهرة = إعداد المنصة (delivery_fee) لا قيمة ثابتة مكتوبة
    String feeText(int v) => 'رسوم التوصيل: ${Money.fmt(v)} ر.ي';
    final feeRow0 = await d.one('settings', where: "key = 'delivery_fee'");
    final fee0 = int.tryParse((feeRow0?['value'] ?? '').toString()) ?? 100000;
    final horizon = (await d.one(
      'stores',
      where: 'id = ?',
      whereArgs: [storeId],
    ))!;
    final freeMin = (horizon['minFreeDelivery'] as int?) ?? 0;
    // متجر بلا حدّ توصيل مجاني (محطة الوقود في بذور الاختبار): يعرض الأجرة،
    // والأجرة تُقرأ من إعداد المنصة وتتبع تعديله
    if (freeMin > 0) {
      expect(
        find.text('توصيل مجاني للطلبات فوق ${Money.fmt(freeMin)} ر.ي'),
        findsOneWidget,
      );
    } else {
      expect(find.text(feeText(fee0)), findsOneWidget);
    }
    final feeStore = await d.one(
      'stores',
      where: "minFreeDelivery = 0 AND status = 'ACTIVE' AND isOpen = 1",
      whereArgs: [],
    );
    expect(
      feeStore,
      isNotNull,
      reason: 'بذور الاختبار تتضمن متجراً بلا حدّ توصيل مجاني',
    );
    // نفتح صفحة المتجر بنفس الدفع الذي يستخدمه السوق (Navigator.push) — فحقل
    // البحث يطابق نصّه أيضاً وبطاقة المتجر قد تكون خارج منطقة البناء
    Future<void> openFeeStore() async {
      Navigator.of(t.element(find.byType(mk.MarketScreen))).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              sd.CustomerStoreDetailsView(store: Store.fromMap(feeStore!)),
        ),
      );
      await rest(t, rounds: 10);
      expect(find.byType(sd.CustomerStoreDetailsView), findsOneWidget);
    }

    await back(t);
    await openFeeStore();
    expect(
      await revealStoreText(t, feeText(fee0)),
      isTrue,
      reason: 'صفحة المتجر تعرض أجرة التوصيل من الإعداد',
    );
    await d.raw(
      "UPDATE settings SET value = '85000' WHERE key = 'delivery_fee'",
    );
    await back(t);
    await openFeeStore();
    expect(
      await revealStoreText(t, feeText(85000)),
      isTrue,
      reason: 'تعديل الأجرة من الإدارة يظهر في صفحة المتجر',
    );
    await d.raw("UPDATE settings SET value = ? WHERE key = 'delivery_fee'", [
      (feeRow0?['value'] ?? '100000').toString(),
    ]);
    await back(t);
    await openStore(t, 'مطعم الأفق');
    expect(
      await d.count(
        'favorites',
        where: "userId = ? AND kind = 'STORE'",
        whereArgs: [uid],
      ),
      0,
    );
    await tapAt(t, find.text('المفضلة').first);
    await rest(t, rounds: 4);
    expect(
      await d.count(
        'favorites',
        where: "userId = ? AND kind = 'STORE' AND refId = ?",
        whereArgs: [uid, storeId],
      ),
      1,
    );
    await tapAt(t, find.textContaining('المفضلة').first);
    await rest(t, rounds: 4);
    expect(
      await d.count(
        'favorites',
        where: "userId = ? AND kind = 'STORE' AND refId = ?",
        whereArgs: [uid, storeId],
      ),
      0,
      reason: 'قلب المتجر يزيل المفضلة',
    );

    // إضافة منتج + المتدرج في صفحة المتجر
    expect(await cartRows(d), isEmpty);
    await tapAt(t, find.text('+ أضف').first);
    await rest(t, rounds: 4);
    var rows = await cartRows(d);
    expect(rows, hasLength(1));
    expect(rows.first['qty'], 1);
    final pid = rows.first['productId'] as int;
    await tapAt(t, find.byTooltip('زيادة الكمية').first);
    await rest(t, rounds: 4);
    rows = await cartRows(d);
    expect(rows.first['qty'], 2);
    expect(d.app.cartCount, 2);
    await tapAt(t, find.byTooltip('تقليل الكمية').first);
    await rest(t, rounds: 4);
    expect((await cartRows(d)).first['qty'], 1);
    await tapAt(t, find.byTooltip('تقليل الكمية').first);
    await rest(t, rounds: 4);
    expect(await cartRows(d), isEmpty, reason: '− عند الكمية 1 تزيل السطر');
    await tapAt(t, find.text('+ أضف').first);
    await rest(t, rounds: 4);
    await tapAt(t, find.byTooltip('زيادة الكمية').first);
    await rest(t, rounds: 4);
    expect((await cartRows(d)).first['qty'], 2);

    // الدفع: المجاميع من القاعدة + المتدرج
    await openCheckout(t);
    // v16.40: بطاقة الأصناف مدمجة افتراضياً — وسّعها للوصول للمتدرج
    await tapAt(t, find.byTooltip('عرض تفاصيل الأصناف'));
    await rest(t, rounds: 2);
    var o = await oracle(d);
    // سطر واحد في السلة: إجمالي السطر = المجموع الفرعي، فيظهر الرقم مرتين
    expect(
      find.text('${Money.fmt(o['sum']!)} ر.ي'),
      findsWidgets,
      reason: 'المجموع الفرعي = Σ سعر×كمية من القاعدة',
    );
    expect(
      find.text('${Money.fmt(o['sum']! + o['fee']!)} ر.ي'),
      findsWidgets,
      reason: 'الإجمالي المستحق = المجموع + الأجرة',
    );
    await snap(t, 'customer_checkout_review_form');
    await tapAt(t, stepBtn(Icons.add_rounded));
    expect((await cartRows(d)).first['qty'], 3);
    o = await oracle(d);
    expect(find.text('${Money.fmt(o['sum']!)} ر.ي'), findsWidgets);
    expect(find.text('${Money.fmt(o['sum']! + o['fee']!)} ر.ي'), findsWidgets);
    await snap(t, 'customer_checkout_stepper_plus');
    await tapAt(t, stepBtn(Icons.remove_rounded));
    expect((await cartRows(d)).first['qty'], 2);
    await tapAt(t, stepBtn(Icons.remove_rounded));
    expect((await cartRows(d)).first['qty'], 1);
    await tapAt(t, stepBtn(Icons.remove_rounded));
    expect(await cartRows(d), isEmpty);
    expect(find.text('سلة التسوق فارغة'), findsOneWidget);
    await snap(t, 'customer_checkout_empty');
    // حد المخزون: نضبط الكمية على المخزون ثم نطلب زيادة
    final stock =
        (await d.raw('SELECT stock FROM products WHERE id = ?', [
              pid,
            ])).first['stock']
            as int;
    if (stock > 0) {
      await t.runAsync(
        () => d.db.rawUpdate(
          'INSERT INTO cart_items (userId, productId, qty, variantId, note) VALUES (?, ?, ?, 0, "")',
          [uid, pid, stock],
        ),
      );
      await back(t);
      await openStore(t, 'مطعم الأفق');
      await openCheckout(t);
      // v16.40: بطاقة الأصناف مدمجة افتراضياً — وسّعها للوصول للمتدرج
      await tapAt(t, find.byTooltip('عرض تفاصيل الأصناف'));
      await rest(t, rounds: 2);
      // الرسالة توست يختفي بعد ≈2.8 ثانية: نختصر المهلة ونلتقطه فوراً
      await tapAt(t, stepBtn(Icons.add_rounded), settleMillis: 0);
      // v16.24: رسالة المحرك الجديدة بلا رقم المخزون (الزبون لا يعرف الكميات)
      final stockMsg = await catchToast(t, 'أكبر من المتاح');
      expect(
        (await cartRows(d)).first['qty'],
        stock,
        reason: 'الكمية لا تتجاوز المخزون',
      );
      expect(stockMsg, isNotEmpty, reason: 'رسالة واضحة لتجاوز المخزون');
      expect(
        stockMsg,
        isNot(contains('Instance of')),
        reason: 'رسالة مفهومة لا اسم صنف برمجي',
      );
      await snap(t, 'customer_checkout_stock_limit');
    }
    await d.raw('DELETE FROM cart_items WHERE userId = ?', [uid]);
    restore();
    expect(auditErrors, isEmpty);
    expect(callFailures, isEmpty, reason: 'كل ضغطة/إدخال وصلت إلى هدفها');
  });

  testWidgets('C3 إتمام الطلب: قيد متوازن + خصم القسيمة + ضغطتان سريعتان', (
    t,
  ) async {
    final restore = installErrorRecorder();
    final d = (await t.runAsync(() => bootDevice(id: 'c3', role: 'CLIENT')))!;
    addTearDown(d.dispose);
    await pumpApp(t, d);
    await goMarket(t);
    await openStore(t, 'مطعم الأفق');
    await tapAt(t, find.text('+ أضف').first);
    await rest(t, rounds: 4);
    await tapAt(t, find.byTooltip('زيادة الكمية').first);
    await rest(t, rounds: 4);
    await openCheckout(t);
    var o = await oracle(d);
    debugPrint('ORACLE delivery: $o');
    // v16.51: رسوم المنصة على العميل 0.5% لطلبات التوصيل — من نفس دالة المحرك
    final cFee =
        eo.customerDeliveryPlatformFee(o['total']! as int, isDelivery: true);
    // v16.30: طريقة الدفع صارت قائمة منسدلة وقيمتها الافتراضية «من رصيدي» —
    // لا حاجة لفتحها وإلا حجبت القائمة زر «مراجعة الطلب» فلم تُفتح الفاتورة
    expect(
      find.text('من رصيدي'),
      findsWidgets,
      reason: 'الدفع من الرصيد هو الافتراضي',
    );
    await snap(t, 'customer_checkout_wallet_form');
    final orders0 = await d.count('orders');
    final bal0 = await pocket(d);
    await tapAt(t, find.text('مراجعة الطلب والمحاسبة →').first);
    await rest(t, rounds: 8);
    expect(find.text('تفاصيل الفاتورة'), findsOneWidget);
    // الإجمالي يظهر مرتين على الفاتورة (البند الكبير + سطر المبلغ المحوَّل/المدفوع)
    expect(
      find.text('${Money.fmt(o['grand']!)} ر.ي'),
      findsWidgets,
      reason: 'إجمالي الفاتورة = المجموع + الأجرة',
    );
    await snap(t, 'customer_checkout_invoice');
    // فشل محلي بسبب رصيد غير كافٍ: لا يُنشأ طلب، وتبقى إعادة المحاولة متاحة.
    await d.raw(
      "UPDATE pockets SET balance = 0 WHERE userId = ? AND currency = 'YER'",
      [uid],
    );
    await tapAt(t, find.text('تأكيد الطلب والدفع ✓').first);
    await rest(t, rounds: 8);
    expect(
      find.textContaining('غير كافٍ'),
      findsOneWidget,
      reason: 'يعرض فشل الدفع رسالة الرصيد',
    );
    expect(await d.count('orders'), orders0, reason: 'فشل الدفع لا ينشئ طلباً');
    expect(
      find.text('تأكيد الطلب والدفع ✓'),
      findsOneWidget,
      reason: 'يمكن إعادة المحاولة بعد معالجة الرصيد',
    );
    await d.raw(
      "UPDATE pockets SET balance = ? WHERE userId = ? AND currency = 'YER'",
      [bal0, uid],
    );
    // ضغطة سريعة مزدوجة على التأكيد
    final confirm = find.text('تأكيد الطلب والدفع ✓');
    await t.runAsync(() async {
      await t.ensureVisible(confirm.first);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(confirm.first);
      await t.tap(confirm.first, warnIfMissed: false);
    });
    await rest(t, rounds: 25);
    expect(find.text('تم إتمام الطلب بنجاح!'), findsOneWidget);
    await snap(t, 'customer_order_success');
    expect(
      await d.count('orders'),
      orders0 + 1,
      reason: 'طلب واحد فقط رغم الضغطتين',
    );
    final ord = (await d.raw(
      'SELECT * FROM orders WHERE customerId = ? ORDER BY id DESC LIMIT 1',
      [uid],
    )).first;
    expect(ord['status'], 'PENDING');
    expect(ord['total'], o['total']);
    expect(ord['deliveryFee'], o['fee']);
    expect(ord['paymentMethod'], 'WALLET');
    final items = await d.rows(
      'order_items',
      where: 'orderId = ?',
      whereArgs: [ord['id']],
    );
    expect(items, hasLength(1));
    expect(items.first['qty'], 2);
    expect(await cartRows(d), isEmpty, reason: 'السلة تُفرغ بعد الطلب');
    final je = (await d.raw(
      "SELECT je.id, je.amount, (SELECT COALESCE(SUM(amount),0) FROM journal_lines l WHERE l.entryId = je.id AND side='DEBIT') AS dr, (SELECT COALESCE(SUM(amount),0) FROM journal_lines l WHERE l.entryId = je.id AND side='CREDIT') AS cr FROM journal_entries je WHERE je.refType = 'ORDER' AND je.refId = ?",
      [ord['id']],
    ));
    expect(je, hasLength(1), reason: 'قيد واحد للطلب');
    expect(je.first['dr'], je.first['cr'], reason: 'مدين = دائن');
    expect(je.first['dr'], (o['grand']! as int) + cFee,
        reason: 'v16.51: القيد يشمل رسم المنصة 0.5% للتوصيل');
    expect(
      await pocket(d),
      bal0 - ((o['grand']! as int) + cFee),
      reason: 'الجيب ينقص بمبلغ الطلب + رسم المنصة مرة واحدة',
    );
    expect(
      find.text('${Money.fmt(((o['grand']! as int) + cFee))} ر.ي'),
      findsOneWidget,
      reason: 'الإجمالي المدفوع على الشاشة (مع رسم المنصة)',
    );
    expect(
      await d.count(
        'notifications',
        where: "userId = ? AND type = 'order' AND title LIKE '%طلبك%'",
        whereArgs: [uid],
      ),
      greaterThan(0),
    );
    await tapAt(t, find.text('تتبع مسار الطلب والكابتن مباشرة →').first);
    expect(find.byType(trk.CustomerOrderTrackingView), findsOneWidget);
    await snap(t, 'customer_order_tracking');
    await back(t);

    // طلب بقسيمة خصم
    await openStore(t, 'مطعم الأفق');
    await tapAt(t, find.text('+ أضف').first);
    await rest(t, rounds: 4);
    await tapAt(t, find.byTooltip('زيادة الكمية').first);
    await rest(t, rounds: 4);
    await openCheckout(t);
    final couponField = find.widgetWithText(
      TextField,
      'رمز القسيمة أو كود الخصم (اختياري)',
    );
    expect(couponField, findsOneWidget);
    await enterText(t, couponField, 'A2Z10');
    await tapAt(t, find.text('تطبيق').first);
    await rest(t, rounds: 8);
    o = await oracle(d, coupon: 'A2Z10');
    // v16.51: رسم المنصة يُحسب من مجموع هذا الطلب (بعد الخصم)
    final cFee2 =
        eo.customerDeliveryPlatformFee(o['total']! as int, isDelivery: true);
    expect(o['discount'], greaterThan(0));
    expect(
      find.text('${Money.fmt(o['grand']!)} ر.ي'),
      findsWidgets,
      reason: 'الإجمالي يشمل الخصم',
    );
    await snap(t, 'customer_checkout_coupon_invoice');
    final orders1 = await d.count('orders');
    final bal1 = await pocket(d);
    await tapAt(t, find.text('تأكيد الطلب والدفع ✓').first);
    await rest(t, rounds: 25);
    expect(find.text('تم إتمام الطلب بنجاح!'), findsOneWidget);
    expect(await d.count('orders'), orders1 + 1);
    final ord2 = (await d.raw(
      'SELECT * FROM orders WHERE customerId = ? ORDER BY id DESC LIMIT 1',
      [uid],
    )).first;
    expect(ord2['total'], o['total'], reason: 'إجمالي الطلب = Σ − الخصم');
    expect(ord2['deliveryFee'], o['fee']);
    expect(
      await pocket(d),
      bal1 - ((o['grand']! as int) + cFee2),
      reason: 'الخصم يُطرح فعلياً من المحفظة (مع رسم المنصة 0.5%)',
    );
    await tapAt(t, find.text('متابعة التسوق').first);

    // سجل التسوق في السوق يعرض الطلبين
    await back(t);
    await tapAt(t, find.text('سجل التسوق').first);
    await rest(t, rounds: 8);
    expect(find.textContaining('ORD-'), findsWidgets);
    await snap(t, 'customer_market_orders');
    restore();
    expect(auditErrors, isEmpty);
    expect(callFailures, isEmpty, reason: 'كل ضغطة/إدخال وصلت إلى هدفها');
  });

  testWidgets('C4 حقول ناقصة وكميات غير صالحة واستلام سفري', (t) async {
    final restore = installErrorRecorder();
    final d = (await t.runAsync(
      () => bootDevice(id: 'c4', userId: 8),
    ))!; // نور — بلا عناوين محفوظة
    addTearDown(d.dispose);
    d.app.isNight = true;
    await pumpApp(t, d);
    await goMarket(t);
    await tapAt(t, find.text('السلة').first);
    await rest(t, rounds: 6);
    expect(find.text('سلة التسوق فارغة'), findsOneWidget);
    await snap(t, 'customer_checkout_empty_from_market');
    await back(t);
    await openStore(t, 'مطعم الأفق');
    await tapAt(t, find.text('+ أضف').first);
    await rest(t, rounds: 4);
    final pid = (await cartRows(d, 8)).first['productId'] as int;
    // كميات غير صالحة عبر محرك التطبيق الحقيقي على القاعدة المعزولة
    final eng = d.app.orders;
    // التقاط الخطأ داخل استدعاء runAsync نفسه: try/catch حول await لا يلتقط
    // خطأ القاعدة في بيئة الاختبار فيُبلَّغ عنه كفشل غير معالَج
    final neg = await t.runAsync(() => fails(() => eng.setCartQty(8, pid, -3)));
    debugPrint('setCartQty(-3) -> ${neg ?? 'لا استثناء'}');
    expect(
      (await cartRows(d, 8)).any((r) => (r['qty'] as int) <= 0),
      isFalse,
      reason: 'لا صف بكمية سالبة أو صفر',
    );
    expect(
      await cartRows(d, 8),
      isEmpty,
      reason: 'الكمية السالبة على سطر موجود تزيله ولا تُحفظ',
    );
    await t.runAsync(() => eng.addToCart(8, pid, 1));
    final huge = await t.runAsync(
      () => fails(() => eng.addToCart(8, pid, 999999)),
    );
    expect(huge, isNotNull, reason: 'الكمية الضخمة تُرفض');
    // v16.24: الرسالة الجديدة «أكبر من المتاح حالياً» بلا رقم مخزون للزبون
    expect('$huge', contains('المتاح'));
    expect((await cartRows(d, 8)).first['qty'], 1);
    await t.runAsync(() => eng.setCartQty(8, pid, 0));
    expect(await cartRows(d, 8), isEmpty, reason: 'الصفر يزيل السطر');
    // أول إضافة (لا سطر موجود): كمية سالبة أو تتجاوز المخزون تُرفض — كانت تُقبل
    final stockOf =
        (await d.raw('SELECT stock FROM products WHERE id = ?', [
              pid,
            ])).first['stock']
            as int;
    final zeroFirst = await t.runAsync(
      () => fails(() => eng.addToCart(8, pid, 0)),
    );
    expect(zeroFirst, isNotNull, reason: 'كمية صفر عند أول إضافة تُرفض');
    final negFirst = await t.runAsync(
      () => fails(() => eng.addToCart(8, pid, -5)),
    );
    expect(negFirst, isNotNull, reason: 'كمية سالبة عند أول إضافة تُرفض');
    expect(await cartRows(d, 8), isEmpty, reason: 'لا يبقى سطر بكمية سالبة');
    if (stockOf < 999999) {
      final hugeFirst = await t.runAsync(
        () => fails(() => eng.addToCart(8, pid, 999999)),
      );
      expect(
        hugeFirst,
        isNotNull,
        reason: 'كمية تتجاوز المخزون عند أول إضافة تُرفض',
      );
      expect('$hugeFirst', contains('المتاح'));
      expect(await cartRows(d, 8), isEmpty);
    }
    await t.runAsync(() => eng.addToCart(8, pid, 1));

    await openCheckout(t);
    t.view.physicalSize = const Size(320, 720);
    await t.pump();
    await rest(t, rounds: 4);
    final addr = find.widgetWithText(TextField, 'العنوان التفصيلي');
    expect(addr, findsOneWidget);
    await enterText(t, addr, '');
    await tapAt(t, find.text('مراجعة الطلب والمحاسبة →').first);
    await rest(t, rounds: 6);
    expect(
      find.textContaining('أدخل عنوان التوصيل'),
      findsOneWidget,
      reason: 'عنوان ناقص = رسالة واضحة',
    );
    expect(
      await d.count('orders', where: 'customerId = ?', whereArgs: [8]),
      0,
      reason: 'لا طلب بلا عنوان',
    );
    await snap(t, 'customer_checkout_missing_address');
    await enterText(t, addr, 'صنعاء — الحي — الشارع');
    await rest(t, rounds: 2);
    expect(
      find.textContaining('أدخل عنوان التوصيل'),
      findsNothing,
      reason: 'تختفي رسالة العنوان بعد تصحيح الحقل',
    );
    // استلام سفري — v16.40: الخيارات صارت قائمة منسدلة؛ نفتح منسدلة الاستلام
    // تحديداً بمفتاحها (منسدلة آلية الشراء تسبقها في الشجرة) ثم نختار البند.
    await tapAt(t, find.byKey(const ValueKey('fulfillment-DELIVERY')));
    await rest(t, rounds: 2);
    await tapAt(t, find.textContaining('استلام سفري').last);
    await rest(t, rounds: 4);
    // v16.31: رمز ✓ أُزيل من نص «مجاني» في صف أجرة التوصيل
    expect(
      find.text('مجاني'),
      findsOneWidget,
      reason: 'الاستلام بلا أجرة توصيل على الشاشة',
    );
    await tapAt(t, find.text('مراجعة الطلب والمحاسبة →').first);
    await rest(t, rounds: 8);
    expect(find.text('تفاصيل الفاتورة'), findsOneWidget);
    await snap(t, 'customer_checkout_pickup_invoice');
    await tapAt(t, find.text('تأكيد الطلب والدفع ✓').first);
    await rest(t, rounds: 25);
    expect(
      await d.count('orders', where: 'customerId = ?', whereArgs: [8]),
      1,
      reason: 'طلب الاستلام يُنشأ',
    );
    final ord = (await d.raw(
      'SELECT * FROM orders WHERE customerId = 8 ORDER BY id DESC LIMIT 1',
    )).first;
    expect('${ord['note']}', startsWith('[استلام سفري'));
    expect(
      ord['deliveryFee'],
      0,
      reason:
          'الاستلام من المحل لا يُحاسَب بأجرة توصيل (v16.19: المحرك يعرف نوع الطلب)',
    );
    expect(
      ord['orderType'],
      'TAKEAWAY',
      reason: 'نوع الطلب يُخزَّن كما تعرضه لوحة التاجر ونقطة البيع',
    );
    expect('${ord['address']}', 'استلام من المتجر — مطعم الأفق');
    // أجرة التوصيل تُحسب على طلب التوصيل فقط — تحقق مباشر من المحرك على القاعدة المعزولة
    final eng2 = d.app.orders;
    await t.runAsync(() => eng2.addToCart(8, pid, 1));
    final p8 = await t.runAsync(
      () => eng2.previewCheckout(
        userId: 8,
        pocketId: null,
        paymentMethod: 'WALLET',
        orderType: 'TAKEAWAY',
      ),
    );
    final pD = await t.runAsync(
      () => eng2.previewCheckout(
        userId: 8,
        pocketId: null,
        paymentMethod: 'WALLET',
        orderType: 'DELIVERY',
      ),
    );
    expect(p8!['ok'], isTrue, reason: 'معاينة الاستلام السفري');
    expect((p8['deliveryFee'] as int), 0);
    expect(
      (pD!['deliveryFee'] as int),
      greaterThan(0),
      reason: 'طلب التوصيل يحمل الأجرة من الإعداد',
    );
    expect(
      (pD['grandYer'] as int) - (p8['grandYer'] as int),
      // v16.51: الفرق = الأجرة + رسم المنصة 0.5% (للتوصيل فقط)
      (pD['deliveryFee'] as int) + (pD['customerPlatformFee'] as int),
    );
    final badType = await t.runAsync(
      () => eng2.checkout(
        userId: 8,
        address: 'صنعاء - حدة',
        paymentMethod: 'WALLET',
        orderType: 'NOVICE',
      ),
    );
    expect(badType!.ok, isFalse, reason: 'نوع طلب مجهول يُرفض');
    expect(
      await d.count('orders', where: 'customerId = ?', whereArgs: [8]),
      1,
      reason: 'النوع المجهول لا ينشئ طلباً',
    );
    // طلب توصيل بلا عنوان يُرفض حتى لو كان نوع الطلب صالحاً
    final noAddr = await t.runAsync(
      () => eng2.checkout(
        userId: 8,
        address: '',
        paymentMethod: 'WALLET',
        orderType: 'DELIVERY',
      ),
    );
    expect(noAddr!.ok, isFalse);
    expect(noAddr.message, contains('عنوان التوصيل'));
    expect(await d.count('orders', where: 'customerId = ?', whereArgs: [8]), 1);
    await t.runAsync(() => eng2.setCartQty(8, pid, 0));
    restore();
    expect(auditErrors, isEmpty);
    expect(callFailures, isEmpty, reason: 'كل ضغطة/إدخال وصلت إلى هدفها');
  });

  testWidgets('C5 دردشة المتجر: نص بخيط المتجر + رسالة فارغة', (t) async {
    final restore = installErrorRecorder();
    final d = (await t.runAsync(() => bootDevice(id: 'c5', role: 'CLIENT')))!;
    addTearDown(d.dispose);
    await pumpApp(t, d);
    await goMarket(t);
    final storeId =
        ((await d.one('stores', where: "name = 'مطعم الأفق'"))!)['id'] as int;
    await openStore(t, 'مطعم الأفق');
    await tapAt(t, find.byTooltip('دردشة مع المتجر — محفوظة أسبوعاً').first);
    await rest(t, rounds: 8);
    expect(find.byType(chat.StoreChatPage), findsOneWidget);
    await snap(t, 'customer_store_chat');
    final n0 = await d.count('chat_messages');
    await enterText(t, find.byType(TextField).last, 'هل البرياني متوفر؟');
    await t.runAsync(() => t.testTextInput.receiveAction(TextInputAction.done));
    await rest(t, rounds: 8);
    final msgs = await d.raw(
      'SELECT * FROM chat_messages ORDER BY id DESC LIMIT 1',
    );
    expect(await d.count('chat_messages'), n0 + 1);
    expect(
      msgs.first['threadKey'],
      'u$uid:s$storeId',
      reason: 'خيط المتجر u{customer}:s{store}',
    );
    expect(msgs.first['fromUserId'], uid);
    expect(msgs.first['body'], 'هل البرياني متوفر؟');
    expect(find.text('هل البرياني متوفر؟'), findsOneWidget);
    expect(
      await d.count(
        'notifications',
        where: 'userId = 3 AND title LIKE ?',
        whereArgs: ['%رسالة زبون%'],
      ),
      greaterThan(0),
      reason: 'صاحب المتجر يُشعّ',
    );
    await snap(t, 'customer_store_chat_sent');
    // رسالة فارغة
    await enterText(t, find.byType(TextField).last, '   ');
    await t.runAsync(() => t.testTextInput.receiveAction(TextInputAction.done));
    await rest(t, rounds: 6);
    expect(
      await d.count('chat_messages'),
      n0 + 1,
      reason: 'الرسالة الفارغة لا تُرسل',
    );
    // ورقة الصورة تفتح؛ الالتقاط نفسه لا يعمل في الاختبارات (لا منصة)
    final imgBtn = find.descendant(
      of: find.byType(chat.StoreChatPage),
      matching: find.byIcon(Icons.image_outlined),
    );
    if (imgBtn.evaluate().isNotEmpty) {
      await tapAt(t, imgBtn.first);
      await rest(t, rounds: 4);
    }
    debugPrint('IMAGE SHEET: ${short(visibleText(t), 300)}');
    await snap(t, 'customer_store_chat_image_sheet');
    await back(t);
    // إضافة التسجيل الصوتي (record) تحتاج منصة غير متاحة في بيئة الاختبار:
    // يسجّلها الهارنس في blockedErrors كدليل «محظور» ولا تُحتسب عيب التطبيق
    debugPrint(
      'BLOCKED(بيئة الاختبار بلا منصة): ${blockedErrors.length} — ${blockedErrors.join(' | ')}',
    );
    restore();
    expect(auditErrors, isEmpty);
    expect(callFailures, isEmpty, reason: 'كل ضغطة/إدخال وصلت إلى هدفها');
  });

  testWidgets(
    'C6 تلميح السحب: مرة واحدة، لا يغطي شريط التنقل، ويُغلق عند مغادرة الرئيسية',
    (t) async {
      final restore = installErrorRecorder();
      final d = (await t.runAsync(() => bootDevice(id: 'c6', role: 'CLIENT')))!;
      addTearDown(d.dispose);
      await pumpApp(t, d);
      const hint =
          'يمكنك تصفح خدمات أكثر بالتبديل بين الواجهات عبر السحب يميناً ويساراً';
      // يظهر بعد ≈1.1 ثانية من أول إطار للرئيسية
      for (var i = 0; i < 20 && find.byType(SnackBar).evaluate().isEmpty; i++) {
        await rest(t, rounds: 1);
      }
      expect(
        find.text(hint),
        findsOneWidget,
        reason: 'تلميح السحب يظهر في أول تشغيل',
      );
      Rect barRect() => t.getRect(
        find
            .ancestor(of: find.text(hint), matching: find.byType(SnackBar))
            .first,
      );
      Rect dockRect() => t.getRect(find.byType(PremiumNavBar).first);
      debugPrint('HINT bar=${barRect()} dock=${dockRect()}');
      expect(
        barRect().bottom,
        lessThanOrEqualTo(dockRect().top + 0.5),
        reason: 'التلميح فوق شريط التنقل ولا يغطيه',
      );
      final flag = await t.runAsync(
        () async => (await SharedPreferences.getInstance()).getBool(
          'a2z_swipe_hint_shown',
        ),
      );
      expect(flag, isTrue, reason: 'علم «شوهد التلميح» محفوظ');
      await snap(t, 'customer_swipe_hint');

      // v16.50: مغادرة التبويب الأول (الأنشطة) إلى السوق تغلق التلميح — عبر
      // زر «تسوق الآن» في شاشة الأنشطة (التنقل الجانبي بالسحب متاح أيضاً)
      await tapAt(t, find.text('تسوق الآن').first);
      await rest(t, rounds: 8);
      expect(
        find.byType(SnackBar),
        findsNothing,
        reason: 'مغادرة الأنشطة تغلق التلميح',
      );
      for (final label in const [
        'السلة',
        'سجل التسوق',
        'المفضلة',
        'المكافآت',
        'الفئات',
      ]) {
        final f = find
            .descendant(
              of: find.byType(PremiumNavBar),
              matching: find.text(label),
            )
            .first;
        final ro = f.evaluate().first.renderObject as RenderBox;
        expect(
          hitReaches(t, ro.localToGlobal(ro.size.center(Offset.zero)), ro),
          isTrue,
          reason: '«$label» في شريط السوق قابل للضغط',
        );
      }
      // شريط السوق بلا زر «الرئيسية» (بالتصميم): زر/إيماءة الرجوع تعيد إلى
      // الأنشطة — التبويب الأول (v16.50 بطلب العميل)
      await back(t);
      await rest(t, rounds: 20);
      expect(
        find.text('تسوق الآن'),
        findsWidgets,
        reason: 'الرجوع من السوق يعيد إلى الأنشطة (التبويب الأول)',
      );
      // v16.52: الشريط الموحد صار في كل التبويبات (طلب العميل) — الاكتشاف
      // بوجوده لم يعد دليلاً على الرئيسية؛ الدليل هو موضع التبويب الحالي
      expect(
        find.byType(cw.A2ZBottomNav),
        findsOneWidget,
        reason: 'الشريط الموحد يظهر في الأنشطة أيضاً (v16.52)',
      );
      expect(
        (find.byType(cw.A2ZBottomNav).evaluate().first.widget
                as cw.A2ZBottomNav)
            .currentIndex,
        0,
        reason: 'الرجوع من السوق يعيد إلى الأنشطة (التبويب الأول)',
      );
      expect(
        find.byType(SnackBar),
        findsNothing,
        reason: 'التلميح لا يتكرر في الجلسة نفسها',
      );

      // التشغيل التالي (العلم محفوظ من التشغيل السابق): لا تلميح
      final d2 = (await t.runAsync(
        () => bootDevice(
          id: 'c6b',
          role: 'CLIENT',
          prefs: {'a2z_swipe_hint_shown': true},
        ),
      ))!;
      addTearDown(d2.dispose);
      await pumpApp(t, d2);
      await rest(t, rounds: 25);
      final leftovers = find
          .byType(SnackBar)
          .evaluate()
          .map((e) => describeControl(t, e.widget))
          .toList();
      debugPrint(
        'HINT second launch: snackBars=${leftovers.length} ${leftovers.join(' | ')}',
      );
      expect(
        find.text(hint),
        findsNothing,
        reason: 'بعد المشاهدة الأولى لا يظهر التلميح مجدداً',
      );
      expect(
        await t.runAsync(
          () async => (await SharedPreferences.getInstance()).getBool(
            'a2z_swipe_hint_shown',
          ),
        ),
        isTrue,
      );
      restore();
      expect(auditErrors, isEmpty);
      expect(callFailures, isEmpty, reason: 'كل ضغطة/إدخال وصلت إلى هدفها');
    },
  );
}
