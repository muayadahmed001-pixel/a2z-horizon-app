// ============================================================
// معرض نظام التصميم A2Z Design Language 2.0
// صفحة قابلة للتمرير تستعرض كل الرموز والمكوّنات — للتحقق البصري
// والاختبارات فقط (غير موصولة بتنقل التطبيق).
// ============================================================
import 'package:flutter/material.dart';

import 'a2z_design.dart';

class DesignGalleryPage extends StatefulWidget {
  const DesignGalleryPage({super.key});

  @override
  State<DesignGalleryPage> createState() => _DesignGalleryPageState();
}

class _DesignGalleryPageState extends State<DesignGalleryPage> {
  int _chipIndex = 0;
  int _tabIndex = 0;
  int _navIndex = 0;
  int _qty = 2;
  int _qtySmall = 1;
  bool _cardSelected = true;
  String? _lastConfirm;

  void _toast(String msg, [A2ZToastType type = A2ZToastType.info]) {
    showA2ZToast(context, msg, type: type);
  }

  @override
  Widget build(BuildContext context) {
    return A2ZPageScaffold(
      appBar: A2ZAppBar(
        title: 'معرض نظام التصميم',
        subtitle: 'A2Z Design Language 2.0',
        actions: <Widget>[
          IconButton(
            tooltip: 'معلومات',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => showA2ZInfoDialog(
              context,
              title: 'نظام التصميم',
              message:
                  'مكتبة رموز ومكوّنات موحدة لكل بوابات A2Z، فاتحة وليلية، تدعم RTL وتكبير الخط.',
            ),
          ),
        ],
      ),
      bottomBar: A2ZBottomBar(
        items: const <A2ZNavItem>[
          A2ZNavItem(
            icon: Icons.home_outlined,
            activeIcon: Icons.home_rounded,
            label: 'الرئيسية',
          ),
          A2ZNavItem(
            icon: Icons.storefront_outlined,
            activeIcon: Icons.storefront_rounded,
            label: 'المتجر',
            badge: 3,
          ),
          A2ZNavItem(
            icon: Icons.receipt_long_outlined,
            activeIcon: Icons.receipt_long_rounded,
            label: 'الطلبات',
          ),
          A2ZNavItem(
            icon: Icons.account_balance_wallet_outlined,
            activeIcon: Icons.account_balance_wallet_rounded,
            label: 'المحفظة',
            badge: 12,
          ),
          A2ZNavItem(
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: 'حسابي',
          ),
        ],
        currentIndex: _navIndex,
        onTap: (int i) => setState(() => _navIndex = i),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: A2ZSpace.xxl),
        children: <Widget>[
          _section('الألوان', 'رموز الهوية الأساسية والدلالية والبرتقالي التجاري', <Widget>[
            _GalleryWrap(children: <Widget>[
              _swatch(context, 'أساسي', Theme.of(context).colorScheme.primary, onColor: Theme.of(context).colorScheme.onPrimary),
              _swatch(context, 'حاوية', Theme.of(context).colorScheme.primaryContainer, onColor: Theme.of(context).colorScheme.onPrimaryContainer),
              _swatch(context, 'تجاري', A2Z.commerceOf(context), onColor: A2ZTokens.of(context).onCommerce),
              _swatch(context, 'تجاري داكن', A2Z.commerceDeepOf(context), onColor: A2ZTokens.of(context).onCommerce),
              _swatch(context, 'تجاري ناعم', A2Z.commerceSoftOf(context)),
              _swatch(context, 'نجاح', A2Z.successOf(context), onColor: A2ZTokens.of(context).successSoft),
              _swatch(context, 'تحذير', A2Z.warningOf(context), onColor: A2ZTokens.of(context).warningSoft),
              _swatch(context, 'خطر', A2Z.dangerOf(context), onColor: A2ZTokens.of(context).dangerSoft),
              _swatch(context, 'معلومة', A2Z.infoOf(context), onColor: A2ZTokens.of(context).infoSoft),
              _swatch(context, 'سطح', Theme.of(context).colorScheme.surface),
              _swatch(context, 'خلفية', A2Z.bgOf(context)),
              _swatch(context, 'حبر', A2Z.inkOf(context), onColor: Theme.of(context).colorScheme.surface),
            ]),
            const SizedBox(height: A2ZSpace.md),
            Container(
              height: 56,
              decoration: BoxDecoration(
                gradient: A2Z.commerceGradientOf(context),
                borderRadius: A2ZRadius.bMd,
              ),
              alignment: Alignment.center,
              child: Text(
                'تدرج CTA التجاري',
                style: TextStyle(
                  color: A2ZTokens.of(context).onCommerce,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ),
          ]),
          _section('المسافات', 'سلم 4 / 8 / 12 / 16 / 20 / 24 / 32', <Widget>[
            _GalleryWrap(children: <Widget>[
              for (final double s in <double>[4, 8, 12, 16, 20, 24, 32])
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: s,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${s.toInt()}',
                      style: A2ZType.caption(context),
                    ),
                  ],
                ),
            ]),
          ]),
          _section('الزوايا', '10 / 14 / 16 / 20 / 28 / كامل', <Widget>[
            _GalleryWrap(children: <Widget>[
              for (final double r in <double>[10, 14, 16, 20, 28, 999])
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(r),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      r >= 999 ? 'كامل' : '${r.toInt()}',
                      style: A2ZType.caption(context),
                    ),
                  ],
                ),
            ]),
          ]),
          _section('الظلال', 'ثلاثة مستويات: بطاقة / بارزة / عائمة', <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: _shadowDemo(context, 'بطاقة', A2ZShadowLevel.card)),
                const SizedBox(width: A2ZSpace.md),
                Expanded(child: _shadowDemo(context, 'بارزة', A2ZShadowLevel.raised)),
                const SizedBox(width: A2ZSpace.md),
                Expanded(child: _shadowDemo(context, 'عائمة', A2ZShadowLevel.floating)),
              ],
            ),
          ]),
          _section('تدرّج الخط', 'Display 28 / H1 22 / H2 18 / H3 15 / Body 14 / Small 12 / Caption 10.5', <Widget>[
            Text('عنوان العرض Display', style: A2ZType.display(context)),
            const SizedBox(height: 6),
            Text('عنوان رئيسي H1', style: A2ZType.h1(context)),
            const SizedBox(height: 6),
            Text('عنوان فرعي H2', style: A2ZType.h2(context)),
            const SizedBox(height: 6),
            Text('عنوان قسم H3', style: A2ZType.h3(context)),
            const SizedBox(height: 6),
            Text('نص أساسي Body 14 — واجهة عربية واضحة.', style: A2ZType.body(context)),
            const SizedBox(height: 6),
            Text('نص صغير Small 12', style: A2ZType.small(context)),
            const SizedBox(height: 6),
            Text('شرح مصغّر Caption 10.5', style: A2ZType.caption(context)),
            const SizedBox(height: A2ZSpace.md),
            Text(
              'الحركة: ${A2ZMotion.fast.inMilliseconds}ms / ${A2ZMotion.base.inMilliseconds}ms / ${A2ZMotion.slow.inMilliseconds}ms — منحنى easeOutCubic مع احترام disableAnimations',
              style: A2ZType.caption(context),
            ),
          ]),
          _section('الأزرار', 'ستة أنماط × ثلاثة أحجام + تحميل + تعطيل', <Widget>[
            _GalleryWrap(children: <Widget>[
              A2ZButton(label: 'أساسي', onPressed: () => _toast('زر أساسي', A2ZToastType.success)),
              A2ZButton(label: 'ثانوي', variant: A2ZButtonVariant.secondary, onPressed: () {}),
              A2ZButton(label: 'محدد', variant: A2ZButtonVariant.outline, onPressed: () {}),
              A2ZButton(label: 'نصي', variant: A2ZButtonVariant.ghost, onPressed: () {}),
              A2ZButton(label: 'خطر', variant: A2ZButtonVariant.danger, icon: Icons.delete_outline_rounded, onPressed: () {}),
              A2ZButton(label: 'شراء الآن', variant: A2ZButtonVariant.commerce, icon: Icons.shopping_cart_rounded, onPressed: () => _toast('أضيف إلى السلة', A2ZToastType.success)),
            ]),
            const SizedBox(height: A2ZSpace.md),
            _GalleryWrap(children: <Widget>[
              A2ZButton(label: 'صغير', size: A2ZButtonSize.sm, onPressed: () {}),
              A2ZButton(label: 'متوسط', size: A2ZButtonSize.md, onPressed: () {}),
              A2ZButton(label: 'كبير', size: A2ZButtonSize.lg, onPressed: () {}),
              const A2ZButton(label: 'تحميل', loading: true, onPressed: _noop),
              const A2ZButton(label: 'معطل', onPressed: null),
              const A2ZButton(label: 'معطل صراحة', enabled: false, onPressed: _noop),
            ]),
            const SizedBox(height: A2ZSpace.md),
            A2ZButton(
              label: 'زر بعرض كامل مع أيقونة في النهاية',
              variant: A2ZButtonVariant.commerce,
              icon: Icons.arrow_forward_rounded,
              iconEnd: true,
              fullWidth: true,
              onPressed: () {},
            ),
          ]),
          _section('البطاقات', 'مستويات ظل + تحديد + شريط لوني + ضغطة', <Widget>[
            A2ZCard(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('بطاقة قياسية', style: A2ZType.h3(context)),
                        const SizedBox(height: 4),
                        Text(
                          'سطح + حد رفيع + ظل بطاقة.',
                          style: A2ZType.small(context, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.credit_card_rounded),
                ],
              ),
            ),
            const SizedBox(height: A2ZSpace.md),
            A2ZCard(
              shadow: A2ZShadowLevel.raised,
              accent: A2Z.commerceOf(context),
              onTap: () => _toast('نقرت البطاقة البارزة'),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('بطاقة بارزة بشريط تجاري', style: A2ZType.h3(context)),
                        const SizedBox(height: 4),
                        Text(
                          'قابلة للنقر مع ظل بارز.',
                          style: A2ZType.small(context, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                  Icon(a2zChevron(context), color: A2Z.ink3Of(context)),
                ],
              ),
            ),
            const SizedBox(height: A2ZSpace.md),
            A2ZCard(
              shadow: A2ZShadowLevel.floating,
              selected: _cardSelected,
              onTap: () => setState(() => _cardSelected = !_cardSelected),
              child: Row(
                children: <Widget>[
                  Icon(
                    _cardSelected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: _cardSelected
                        ? Theme.of(context).colorScheme.primary
                        : A2Z.ink3Of(context),
                  ),
                  const SizedBox(width: A2ZSpace.md),
                  Expanded(
                    child: Text(
                      _cardSelected ? 'بطاقة محددة (اضغط للتبديل)' : 'بطاقة غير محددة (اضغط للتبديل)',
                      style: A2ZType.body(context, weight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ]),
          _section('حقول الإدخال', 'تسمية + خطأ تحت الحقل + عدّاد + مسح + بحث', <Widget>[
            const A2ZTextField(
              label: 'الاسم الكامل',
              hint: 'أدخل اسمك',
              prefixIcon: Icons.person_outline_rounded,
              showClear: true,
              maxLength: 40,
            ),
            const SizedBox(height: A2ZSpace.md),
            const A2ZTextField(
              label: 'المبلغ',
              hint: '0',
              prefixIcon: Icons.payments_outlined,
              prefixText: 'ر.ي ',
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: A2ZSpace.md),
            const A2ZTextField(
              label: 'رقم الهاتف',
              hint: '7XXXXXXXX',
              prefixIcon: Icons.phone_iphone_rounded,
              errorText: 'رقم الهاتف غير صحيح',
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: A2ZSpace.md),
            const A2ZTextField(
              label: 'ملاحظة (للقراءة فقط)',
              initialValue: 'التوصيل بعد صلاة العصر',
              readOnly: true,
              prefixIcon: Icons.notes_rounded,
            ),
            const SizedBox(height: A2ZSpace.md),
            A2ZSearchField(
              onChanged: (_) {},
              onFilter: () => _toast('فتح الفلاتر'),
            ),
          ]),
          _section('الرقاقات والشارات والصور الرمزية', 'فلتر / اختيار / حالة', <Widget>[
            _GalleryWrap(children: <Widget>[
              for (int i = 0; i < 3; i++)
                A2ZChip(
                  label: <String>['الكل', 'مطاعم', 'بقالة'][i],
                  icon: <IconData?>[null, Icons.restaurant_rounded, Icons.storefront_rounded][i],
                  count: <int?>[12, 5, 7][i],
                  selected: _chipIndex == i,
                  onTap: () => setState(() => _chipIndex = i),
                ),
            ]),
            const SizedBox(height: A2ZSpace.sm),
            _GalleryWrap(children: <Widget>[
              const A2ZChip(label: 'اختيار مفرد', kind: A2ZChipKind.choice, onTap: _noop),
              const A2ZChip(label: 'محدد', kind: A2ZChipKind.choice, selected: true, onTap: _noop),
              const A2ZChip(label: 'قيد التنفيذ', kind: A2ZChipKind.status, tone: A2ZTone.warning),
              const A2ZChip(label: 'مكتمل', kind: A2ZChipKind.status, tone: A2ZTone.success, icon: Icons.check_rounded),
              const A2ZChip(label: 'ملغي', kind: A2ZChipKind.status, tone: A2ZTone.danger),
              const A2ZChip(label: 'تجاري', kind: A2ZChipKind.status, tone: A2ZTone.commerce, icon: Icons.local_fire_department_rounded),
              const A2ZChip(label: 'معلومة', kind: A2ZChipKind.status, tone: A2ZTone.info, dense: true),
            ]),
            const SizedBox(height: A2ZSpace.md),
            _GalleryWrap(children: <Widget>[
              const A2ZBadge(dot: true),
              const A2ZBadge(count: 3),
              const A2ZBadge(count: 120),
              const A2ZBadge(label: 'جديد', tone: A2ZTone.commerce),
              const A2ZBadge(label: 'مكتمل', tone: A2ZTone.success),
              A2ZBadge(
                count: 5,
                child: Icon(
                  Icons.notifications_none_rounded,
                  size: 28,
                  color: A2Z.inkOf(context),
                ),
              ),
            ]),
            const SizedBox(height: A2ZSpace.md),
            _GalleryWrap(children: <Widget>[
              const A2ZAvatar(name: 'أحمد اليماني', size: 48),
              const A2ZAvatar(name: 'سارة', size: 44),
              const A2ZAvatar(name: 'محمد علي', size: 48, tone: A2ZTone.commerce),
              const A2ZAvatar(size: 40),
              const A2ZAvatar(name: 'ن', size: 40, circle: false),
            ]),
          ]),
          _section('الورقات والحوارات والتوست', 'اضغط للتجربة', <Widget>[
            _GalleryWrap(children: <Widget>[
              A2ZButton(
                label: 'ورقة سفلية',
                variant: A2ZButtonVariant.secondary,
                icon: Icons.swipe_up_rounded,
                onPressed: () => showA2ZSheet<void>(
                  context,
                  title: 'خيارات الطلب',
                  subtitle: 'اختر الإجراء المناسب',
                  icon: Icons.receipt_long_rounded,
                  action: A2ZBadge(label: 'جديد', tone: A2ZTone.commerce),
                  footer: A2ZButton(
                    label: 'حفظ',
                    fullWidth: true,
                    onPressed: () => Navigator.pop(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: const <Widget>[
                      A2ZTextField(
                        label: 'ملاحظة للمتجر',
                        hint: 'مثال: بدون بصل',
                        maxLines: 3,
                        minLines: 2,
                      ),
                      SizedBox(height: A2ZSpace.md),
                      A2ZListTile(
                        leading: Icon(Icons.local_shipping_outlined),
                        title: 'التوصيل السريع',
                        subtitle: 'خلال 30 دقيقة',
                        chevron: true,
                      ),
                      A2ZListTile(
                        leading: Icon(Icons.storefront_outlined),
                        title: 'الاستلام من الفرع',
                        subtitle: 'جاهز خلال 15 دقيقة',
                        chevron: true,
                      ),
                    ],
                  ),
                ),
              ),
              A2ZButton(
                label: 'تأكيد الحذف',
                variant: A2ZButtonVariant.danger,
                icon: Icons.delete_outline_rounded,
                onPressed: () async {
                  final bool ok = await showA2ZConfirmDialog(
                    context,
                    title: 'حذف المنتج؟',
                    message: 'لا يمكن التراجع عن هذا الإجراء.',
                    confirmLabel: 'حذف',
                    danger: true,
                  );
                  if (!mounted) return;
                  setState(() => _lastConfirm = ok ? 'تم التأكيد' : 'تم الإلغاء');
                  _toast(ok ? 'تم تأكيد الحذف' : 'أُلغي الإجراء',
                      ok ? A2ZToastType.success : A2ZToastType.info);
                },
              ),
              A2ZButton(
                label: 'حوار معلومات',
                variant: A2ZButtonVariant.outline,
                icon: Icons.info_outline_rounded,
                onPressed: () => showA2ZInfoDialog(
                  context,
                  title: 'تم حفظ التغييرات',
                  message: 'سيتم تحديث بياناتك عند استعادة الاتصال.',
                  icon: Icons.cloud_done_rounded,
                ),
              ),
            ]),
            if (_lastConfirm != null) ...<Widget>[
              const SizedBox(height: A2ZSpace.sm),
              Text(
                'نتيجة آخر حوار: $_lastConfirm',
                style: A2ZType.small(context, color: A2Z.ink3Of(context)),
              ),
            ],
            const SizedBox(height: A2ZSpace.sm),
            _GalleryWrap(children: <Widget>[
              A2ZButton(
                label: 'توست نجاح',
                size: A2ZButtonSize.sm,
                variant: A2ZButtonVariant.secondary,
                onPressed: () => _toast('تم حفظ التغييرات بنجاح', A2ZToastType.success),
              ),
              A2ZButton(
                label: 'توست خطأ',
                size: A2ZButtonSize.sm,
                variant: A2ZButtonVariant.secondary,
                onPressed: () => _toast('تعذّر إتمام العملية', A2ZToastType.error),
              ),
              A2ZButton(
                label: 'توست معلومة',
                size: A2ZButtonSize.sm,
                variant: A2ZButtonVariant.secondary,
                onPressed: () => _toast('لديك طلب جديد', A2ZToastType.info),
              ),
              A2ZButton(
                label: 'توست تحذير',
                size: A2ZButtonSize.sm,
                variant: A2ZButtonVariant.secondary,
                onPressed: () => _toast('الاتصال ضعيف — سيُحفظ محلياً', A2ZToastType.warning),
              ),
            ]),
          ]),
          _section('حالات الفراغ والخطأ والتحميل', 'مكوّنات حالات موحدة', <Widget>[
            A2ZCard(
              padding: const EdgeInsets.symmetric(vertical: A2ZSpace.sm),
              child: A2ZEmptyState(
                icon: Icons.shopping_basket_outlined,
                title: 'سلتك فارغة',
                message: 'ابدأ بإضافة منتجات من السوق أو المتاجر القريبة.',
                actionLabel: 'تصفّح السوق',
                onAction: () => _toast('الانتقال إلى السوق'),
                compact: true,
              ),
            ),
            const SizedBox(height: A2ZSpace.md),
            A2ZCard(
              padding: const EdgeInsets.symmetric(vertical: A2ZSpace.sm),
              child: A2ZErrorState(
                compact: true,
                onRetry: () => _toast('إعادة المحاولة', A2ZToastType.info),
              ),
            ),
            const SizedBox(height: A2ZSpace.md),
            const A2ZCard(
              child: A2ZLoadingView(label: 'جارٍ تحميل الطلبات…'),
            ),
            const SizedBox(height: A2ZSpace.md),
            A2ZCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const A2ZSkeleton(width: 140, height: 16),
                  const SizedBox(height: A2ZSpace.md),
                  const A2ZSkeleton(height: 12),
                  const SizedBox(height: A2ZSpace.sm),
                  const A2ZSkeleton(width: 220, height: 12),
                  const SizedBox(height: A2ZSpace.lg),
                  A2ZSkeletonList(count: 3, itemHeight: 60),
                ],
              ),
            ),
          ]),
          _section('الشريط العلوي ورأس القسم', 'عادي / كبير + «عرض الكل»', <Widget>[
            ClipRRect(
              borderRadius: A2ZRadius.bMd,
              child: Container(
                height: 56,
                color: A2Z.bgOf(context),
                child: A2ZAppBar(
                  title: 'عنوان الشاشة',
                  subtitle: 'وصف مختصر',
                  automaticallyImplyLeading: false,
                  actions: <Widget>[
                    IconButton(
                      tooltip: 'بحث',
                      icon: const Icon(Icons.search_rounded),
                      onPressed: _noop,
                    ),
                    IconButton(
                      tooltip: 'المزيد',
                      icon: const Icon(Icons.more_vert_rounded),
                      onPressed: _noop,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: A2ZSpace.md),
            ClipRRect(
              borderRadius: A2ZRadius.bMd,
              child: Container(
                height: 92,
                color: A2Z.bgOf(context),
                child: A2ZAppBar(
                  title: 'عنوان كبير',
                  subtitle: 'نمط العنوان الكبير',
                  large: true,
                  automaticallyImplyLeading: false,
                ),
              ),
            ),
            const SizedBox(height: A2ZSpace.md),
            A2ZSectionHeader(
              title: 'الأقسام',
              subtitle: 'رأس قسم مع «عرض الكل»',
              icon: Icons.grid_view_rounded,
              onAction: () => _toast('عرض كل الأقسام'),
            ),
          ]),
          _section('البطاقات الإحصائية', 'أيقونة + تسمية + قيمة + اتجاه', <Widget>[
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final int cols = c.maxWidth >= 620 ? 3 : 2;
                final double w = (c.maxWidth - (cols - 1) * A2ZSpace.md) / cols;
                return Wrap(
                  spacing: A2ZSpace.md,
                  runSpacing: A2ZSpace.md,
                  children: <Widget>[
                    SizedBox(
                      width: w,
                      child: A2ZStatTile(
                        icon: Icons.payments_rounded,
                        label: 'إجمالي المبيعات',
                        value: '2,450,000 ر.ي',
                        trend: '12% عن أمس',
                        onTap: () => _toast('إجمالي المبيعات'),
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: const A2ZStatTile(
                        icon: Icons.receipt_long_rounded,
                        label: 'طلبات اليوم',
                        value: '38',
                        sub: 'منها 6 قيد التوصيل',
                        tone: A2ZTone.commerce,
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: const A2ZStatTile(
                        icon: Icons.inventory_2_rounded,
                        label: 'منتجات منخفضة',
                        value: '7',
                        trend: '3% انخفاض',
                        trendUp: false,
                        tone: A2ZTone.warning,
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: const A2ZStatTile(
                        icon: Icons.verified_rounded,
                        label: 'معدل التسليم',
                        value: '98%',
                        tone: A2ZTone.success,
                      ),
                    ),
                  ],
                );
              },
            ),
          ]),
          _section('صفوف القوائم', 'أيقونة + عنوان + وصف + ذيل + سهم', <Widget>[
            A2ZCard(
              padding: const EdgeInsets.symmetric(vertical: A2ZSpace.xs),
              child: Column(
                children: <Widget>[
                  A2ZListTile(
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      child: Icon(
                        Icons.location_on_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    title: 'عناوين التوصيل',
                    subtitle: 'صنعاء — شارع حدة',
                    chevron: true,
                    onTap: () => _toast('عناوين التوصيل'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  A2ZListTile(
                    leading: Icon(Icons.notifications_none_rounded, color: A2Z.ink3Of(context)),
                    title: 'الإشعارات',
                    subtitle: 'تنبيهات الطلبات والعروض',
                    trailing: const A2ZBadge(count: 4),
                    onTap: () => _toast('الإشعارات'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  A2ZListTile(
                    leading: Icon(Icons.logout_rounded, color: A2Z.dangerOf(context)),
                    title: 'تسجيل الخروج',
                    danger: true,
                    onTap: () => _toast('تسجيل الخروج', A2ZToastType.warning),
                  ),
                ],
              ),
            ),
          ]),
          _section('العدّاد', 'كمية بـ +/- مع حدود دنيا/عليا وقيمة قابلة للتعديل', <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text('الكمية (0–10)', style: A2ZType.small(context)),
                ),
                A2ZStepper(
                  value: _qty,
                  min: 0,
                  max: 10,
                  suffix: 'قطعة',
                  onChanged: (int v) => setState(() => _qty = v),
                ),
              ],
            ),
            const SizedBox(height: A2ZSpace.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text('مضغوط (1–3)', style: A2ZType.small(context)),
                ),
                A2ZStepper(
                  value: _qtySmall,
                  min: 1,
                  max: 3,
                  compact: true,
                  onChanged: (int v) => setState(() => _qtySmall = v),
                ),
              ],
            ),
          ]),
          _section('تبويبات الفلترة', 'أفقية قابلة للتمرير', <Widget>[
            A2ZFilterTabs(
              padding: EdgeInsets.zero,
              tabs: const <A2ZFilterTab>[
                A2ZFilterTab('الكل', count: 24),
                A2ZFilterTab('قيد التنفيذ', icon: Icons.local_shipping_outlined, count: 6),
                A2ZFilterTab('مكتملة', icon: Icons.check_circle_outline_rounded, count: 15),
                A2ZFilterTab('ملغاة', icon: Icons.cancel_outlined, count: 3),
              ],
              selectedIndex: _tabIndex,
              onChanged: (int i) => setState(() => _tabIndex = i),
            ),
          ]),
          _section('شريط الحالة الشبكية', 'غير متصل / متصل / مزامنة', <Widget>[
            ClipRRect(
              borderRadius: A2ZRadius.bMd,
              child: Column(
                children: <Widget>[
                  A2ZNetworkBanner(
                    status: A2ZNetworkStatus.offline,
                    onRetry: () => _toast('جارٍ إعادة المحاولة…'),
                  ),
                  A2ZNetworkBanner(
                    status: A2ZNetworkStatus.online,
                    onRetry: () => _toast('تم استعادة الاتصال', A2ZToastType.success),
                  ),
                  const A2ZNetworkBanner(status: A2ZNetworkStatus.syncing),
                ],
              ),
            ),
          ]),
          _section('المبالغ', 'A2ZMoneyText عبر Money.fmt — الوحدة الصغرى 0.01', <Widget>[
            _GalleryWrap(children: <Widget>[
              A2ZMoneyText(250000),
              A2ZMoneyText(125050),
              A2ZMoneyText(3347798089, style: A2ZType.h2(context)),
              A2ZMoneyText(-50000),
              A2ZMoneyText(9900, tone: A2ZTone.success, showSign: true),
              A2ZMoneyText(500000, tone: A2ZTone.commerce),
              A2ZMoneyText(100000, currency: 'SAR'),
            ]),
          ]),
        ],
      ),
    );
  }

  static void _noop() {}

  Widget _section(String title, String subtitle, List<Widget> children) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        A2ZSpace.lg,
        A2ZSpace.lg,
        A2ZSpace.lg,
        A2ZSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          A2ZSectionHeader(
            title: title,
            subtitle: subtitle,
            padding: const EdgeInsets.only(bottom: A2ZSpace.sm),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _swatch(BuildContext context, String label, Color color, {Color? onColor}) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool needsBorder = color.computeLuminance() > 0.85;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 78,
          height: 46,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(A2ZRadius.sm),
            border: Border.all(
              color: needsBorder ? cs.outline : cs.outline.withValues(alpha: 0.3),
            ),
          ),
          alignment: Alignment.center,
          child: onColor == null
              ? null
              : Text(
                  'Aa',
                  style: TextStyle(
                    color: onColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 84,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: A2ZType.caption(context, color: A2Z.ink3Of(context)),
          ),
        ),
      ],
    );
  }

  Widget _shadowDemo(BuildContext context, String label, A2ZShadowLevel level) {
    return Container(
      height: 76,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(A2ZRadius.md),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        boxShadow: a2zShadows(context, level),
      ),
      alignment: Alignment.center,
      child: Text(label, style: A2ZType.small(context, weight: FontWeight.w700)),
    );
  }
}

/// صف عناصر ملتفّ يتكيّف مع العرض الضيق.
class _GalleryWrap extends StatelessWidget {
  const _GalleryWrap({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: A2ZSpace.sm,
      runSpacing: A2ZSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}
