// ============================================================
// A2Z HORIZON — بطاقة تقييمات ومراجعات المتجر + بلاغ عن متجر نصاب
// v16.13 طلب العميل 8/12: «أشتي أعمل تقييم وتعليق أو مراجعة… واذا في
// متجر نصاب يحذرو المستخدمين ويقدرو يعملو بلاغ»
// - نجوم 1-5 + تعليق — تقييم واحد لكل مستخدم (يُحدَّث عند الإعادة)
// - بلاغ بأسباب جاهزة — بلاغ مفتوح واحد لكل مستخدم لكل متجر
// - تنبيه تحذيري يظهر للزبائن عند ≥2 مستخدم مختلف يبلّغون
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class StoreReviewsCard extends StatefulWidget {
  final Store store;
  const StoreReviewsCard({super.key, required this.store});

  @override
  State<StoreReviewsCard> createState() => _StoreReviewsCardState();
}

class _StoreReviewsCardState extends State<StoreReviewsCard> {
  Future<(List<StoreReview>, int)> _load() async {
    final app = context.read<AppState>();
    final reviews = await app.repo.storeReviews(widget.store.id);
    final reports = await app.repo.storeOpenReportCount(widget.store.id);
    return (reviews, reports);
  }

  void _reload() => setState(() {});

  // ---------- تقييم ومراجعة ----------
  Future<void> _addReview() async {
    final app = context.read<AppState>();
    if (app.me == null) {
      A2ZToast.error(context, 'سجّل الدخول أولاً لتقييم المتجر');
      return;
    }
    int stars = 5;
    final commentCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(children: [
            Icon(Icons.star_rounded, color: A2Z.gold, size: 22), // v16.42: ذهب الهوية بدل amber دخيل
            const SizedBox(width: 8),
            const Text('تقييم ومراجعة المتجر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 1; i <= 5; i++)
                    InkWell(
                      onTap: () => setD(() => stars = i),
                      child: Icon(
                        i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: A2Z.gold, // v16.42: ذهب الهوية بدل amber الدخيل
                        size: 34,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                maxLength: 300,
                decoration: const InputDecoration(labelText: 'مراجعتك — تجربتك مع المتجر (اختياري)', border: OutlineInputBorder(), counterText: ''),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال التقييم')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final r = await app.repo.addStoreReview(userId: app.me!.id, storeId: widget.store.id, rating: stars, comment: commentCtrl.text.trim());
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    _reload();
  }

  // ---------- بلاغ عن المتجر (نصاب) ----------
  Future<void> _addReport() async {
    final app = context.read<AppState>();
    if (app.me == null) {
      A2ZToast.error(context, 'سجّل الدخول أولاً للإبلاغ عن المتجر');
      return;
    }
    final reasons = <(String, IconData)>[
      ('متجر نصاب — لا يسلّم بعد الدفع', Icons.gpp_bad_rounded),
      ('لا يرد على الطلبات', Icons.phone_disabled_rounded),
      ('المنتج مختلف عن الصورة', Icons.image_not_supported_outlined),
      ('أسعار مضللة', Icons.price_change_rounded),
      ('أخرى', Icons.more_horiz_rounded),
    ];
    String? reason;
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(children: [
            Icon(Icons.gpp_bad_rounded, color: A2Z.destructiveOf(ctx), size: 22),
            const SizedBox(width: 8),
            const Text('الإبلاغ عن المتجر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('بلاغك يُراجع من إدارة المنصة — تحمي زبائن آخرين 🛡️', style: TextStyle(fontSize: 11.5)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: ValueKey('report-reason-$reason'),
                initialValue: reason,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'سبب البلاغ',
                  prefixIcon: const Icon(Icons.flag_rounded, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(ctx),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: [
                  for (final r in reasons)
                    DropdownMenuItem(
                      value: r.$1,
                      child: Row(children: [
                        Icon(r.$2, size: 17),
                        const SizedBox(width: 8),
                        Expanded(child: Text(r.$1)),
                      ]),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setD(() => reason = v);
                },
              ),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'تفاصيل إضافية (اختياري)', border: OutlineInputBorder(), counterText: ''),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
              onPressed: reason == null ? null : () => Navigator.pop(ctx, true),
              child: const Text('إرسال البلاغ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final r = await app.repo.addStoreReport(userId: app.me!.id, storeId: widget.store.id, reason: reason ?? '', note: noteCtrl.text.trim());
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<StoreReview>, int)>(
      future: _load(),
      builder: (context, snap) {
        final reviews = snap.data?.$1 ?? const <StoreReview>[];
        final reports = snap.data?.$2 ?? 0;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // تحذير البلاغات — يظهر عند مستخدمين مختلفين اثنين فأكثر
              if (reports >= 2)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: A2Z.destructiveOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: A2Z.destructiveOf(context), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تنبيه: أبلغ $reports مستخدمين مختلفين عن هذا المتجر — تعامل بحذر واطلب الدفع عند الاستلام',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.destructiveOf(context)),
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Icon(Icons.star_rounded, color: A2Z.gold, size: 20), // v16.42: ذهب الهوية
                  const SizedBox(width: 6),
                  // v16.19 (تدقيق): العنوان والتقييم داخل Flexible — الصف كان يتجاوز
                  // حده بقليل على الشاشات الضيقة ومع تكبير خط النظام
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'تقييمات الزبائن',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${widget.store.rating.toStringAsFixed(1)} ★',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.goldDark), // v16.42: ذهب الهوية الداكن
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _addReview,
                    icon: const Icon(Icons.rate_review_outlined, size: 16),
                    label: const Text('أضف تقييمك', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (reviews.isEmpty)
                Text('لا تقييمات بعد — كن أول من يقيّم هذا المتجر بصدق', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)))
              else
                for (final rv in reviews.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(rv.userName, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                            ),
                            for (int i = 1; i <= 5; i++)
                              Icon(
                                i <= rv.rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                color: A2Z.gold, // v16.42: ذهب الهوية
                                size: 14,
                              ),
                          ],
                        ),
                        if (rv.comment.isNotEmpty)
                          Text(rv.comment, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                      ],
                    ),
                  ),
              if (reviews.length > 5)
                Text('… و${reviews.length - 5} مراجعات أخرى', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              const Divider(height: 18),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addReport,
                  icon: Icon(Icons.flag_rounded, size: 16, color: A2Z.destructiveOf(context)),
                  label: Text('الإبلاغ عن المتجر (نصاب أو مشكلة)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.destructiveOf(context))),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
