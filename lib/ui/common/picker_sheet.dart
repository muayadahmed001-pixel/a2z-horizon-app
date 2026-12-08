// ============================================================
// A2Z HORIZON — المنتقي البحثي الموحد (REQ العميل 30/11 الجديد)
// زر واحد في الشاشة يفتح ورقة سفلية فيها: مربع بحث + قائمة الخيارات
// (وكلاء / حسابات بنوك / محافظ / أي قائمة اختيار) — لا تشويش ولا شغل مساحة.
// البحث يطبّع العربية (الهمزات/التاء المربوطة/التشكيل) فلا يفوت خيار بسبب كتابة الاسم.
// بعد الاختيار يغلق الورقة ويعيد الخيار للمتصل الذي يمرّر تلقائياً للخطوة التالية
// (تقنية 1-2-3: اختر ← أكمل ← أرسل).
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import 'sheets.dart';

/// عنصر واحد في المنتقي — [value] هو القيمة المرجعة عند الاختيار
class A2ZPickerItem<T> {
  final T value;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? tint;
  final String? badge; // شارة صغيرة أعلى اليمين (عملة / متاح / موثق…)

  const A2ZPickerItem({
    required this.value,
    required this.title,
    this.subtitle,
    this.icon,
    this.tint,
    this.badge,
  });
}

/// تطبيع نص عربي للبحث: إزالة التشكيل وتوحيد الهمزات والألف والياء والتاء المربوطة
String normalizeArabic(String s) {
  final out = StringBuffer();
  for (final ch in s.characters) {
    switch (ch) {
      case 'أ' || 'إ' || 'آ' || 'ٱ':
        out.write('ا');
      case 'ة':
        out.write('ه');
      case 'ى':
        out.write('ي');
      case 'ؤ':
        out.write('و');
      case 'ئ':
        out.write('ي');
      default:
        // التشكيل وال tatweel تُحذف
        if (const {
          '\u064B', '\u064C', '\u064D', '\u064E',
          '\u064F', '\u0650', '\u0651', '\u0652',
          '\u0640',
        }.contains(ch)) {
          continue;
        }
        out.write(ch);
    }
  }
  return out.toString().toLowerCase();
}

class A2ZSearchPickerSheet {
  A2ZSearchPickerSheet._();

  /// يفتح الورقة ويعيد العنصر المختار (أو null عند الإلغاء)
  static Future<A2ZPickerItem<T>?> show<T>({
    required BuildContext context,
    required String title,
    String? subtitle,
    required List<A2ZPickerItem<T>> items,
    A2ZPickerItem<T>? selected,
    String? searchHint,
    String? emptyText,
    String Function(int count)? countLabel,
    double maxHeightFactor = 0.88,
  }) {
    return A2ZBottomSheet.show<A2ZPickerItem<T>>(
      context: context,
      title: title,
      subtitle: subtitle ?? 'ابحث واختر — القائمة تحتمل مئات الخيارات',
      titleIcon: Icons.travel_explore_rounded,
      maxHeightFactor: maxHeightFactor,
      builder: (sheetCtx) => _PickerBody<T>(
        items: items,
        selected: selected,
        searchHint: searchHint ?? 'ابحث بالاسم أو الرقم…',
        emptyText: emptyText ?? 'لا نتائج مطابقة لبحثك',
        countLabel: countLabel,
      ),
    );
  }
}

class _PickerBody<T> extends StatefulWidget {
  final List<A2ZPickerItem<T>> items;
  final A2ZPickerItem<T>? selected;
  final String searchHint;
  final String emptyText;
  final String Function(int count)? countLabel;

  const _PickerBody({
    required this.items,
    this.selected,
    required this.searchHint,
    required this.emptyText,
    this.countLabel,
  });

  @override
  State<_PickerBody<T>> createState() => _PickerBodyState<T>();
}

class _PickerBodyState<T> extends State<_PickerBody<T>> {
  String _q = '';

  List<A2ZPickerItem<T>> get _filtered {
    final q = normalizeArabic(_q.trim());
    if (q.isEmpty) return widget.items;
    return widget.items.where((it) {
      final t = normalizeArabic(it.title);
      final s = normalizeArabic(it.subtitle ?? '');
      return t.contains(q) || s.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = _filtered;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // مربع البحث: أول ما تفتح الورقة الكيبورد جاهز — بحث فوري بلا زر
        TextField(
          autofocus: widget.items.length > 6,
          onChanged: (v) => setState(() => _q = v),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: widget.searchHint,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _q = ''),
                  ),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            widget.countLabel?.call(list.length) ??
                '${list.length} من ${widget.items.length}',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: A2Z.ink3Of(context),
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Icon(Icons.search_off_rounded, size: 40, color: A2Z.ink3Of(context)),
                const SizedBox(height: 10),
                Text(
                  widget.emptyText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: A2Z.ink3Of(context),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          )
        else
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: list.length,
              padding: const EdgeInsets.only(bottom: 4),
              itemBuilder: (ctx, i) {
                final it = list[i];
                final isSel = widget.selected != null &&
                    identical(widget.selected!.value, it.value);
                final tint = it.tint ?? cs.primary;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Material(
                    color: isSel ? tint.withValues(alpha: 0.08) : A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(it),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSel ? tint : A2Z.lineOf(context),
                            width: isSel ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: tint.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Icon(it.icon ?? Icons.check_rounded,
                                  size: 20, color: tint),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          it.title,
                                          style: TextStyle(
                                            fontFamily: 'A2Z',
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                            color: A2Z.inkOf(context),
                                            height: 1.3,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (it.badge != null &&
                                          it.badge!.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: tint.withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(7),
                                          ),
                                          child: Text(
                                            it.badge!,
                                            style: TextStyle(
                                              fontFamily: 'A2Z',
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w900,
                                              color: tint,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (it.subtitle != null &&
                                      it.subtitle!.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      it.subtitle!,
                                      style: TextStyle(
                                        fontFamily: 'A2Z',
                                        fontSize: 10.5,
                                        color: A2Z.ink3Of(context),
                                        height: 1.4,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              isSel
                                  ? Icons.check_circle_rounded
                                  : Icons.chevron_left_rounded,
                              size: 21,
                              color: isSel ? tint : A2Z.ink3Of(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
