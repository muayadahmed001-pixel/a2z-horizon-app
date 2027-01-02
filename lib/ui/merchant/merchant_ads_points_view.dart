// ============================================================
// A2Z HORIZON — صفحة الإعلانات بالنقاط (v16.20)
// محفظة النقاط + شراء النقاط + إنشاء إعلان (نطاق × مدة) + سجل النقاط
// قاعدة التكلفة: سعر النطاق في اليوم × عدد الأيام — تُخصم من رصيد النقاط
// ============================================================
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../common/image_pick_sheet.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../../core/theme.dart';
import 'server_ads_points_view.dart';

/// صياغة عربية صحيحة لمدة الإعلان (دورة 23): يوم واحد • يومان • 3-10 أيام • 11+ يوماً
String _adDurationLabel(int d) {
  if (d == 1) return 'يوم واحد';
  if (d == 2) return 'يومان';
  if (d >= 3 && d <= 10) return '$d أيام';
  return '$d يوماً';
}

class MerchantAdsPointsView extends StatefulWidget {
  final int? storeId;
  final String storeName;
  const MerchantAdsPointsView({super.key, this.storeId, this.storeName = ''});

  @override
  State<MerchantAdsPointsView> createState() => _MerchantAdsPointsViewState();
}

class _MerchantAdsPointsViewState extends State<MerchantAdsPointsView> {
  // بيانات الصفحة: المحفظة + إعلانات المتجر + سجل النقاط
  Future<List<dynamic>>? _load;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final app = context.read<AppState>();
    final me = app.me;
    final sid = widget.storeId;
    if (me == null || sid == null) {
      _load = Future.value(<dynamic>[null, <AdCampaign>[], <PointsLog>[]]);
      return;
    }
    // صاحب المتجر = المستخدم المسجل (نفس من تُخصم منه النقاط والجيب)
    _load = Future.wait([
      app.repo.pointsWalletFor(me.id, sid),
      app.repo.adsForStore(sid),
      app.repo.pointsLogsFor(me.id, sid),
    ]);
  }

  /// الأيام المتبقية للإعلان من تاريخ انتهائه
  int _adDaysLeft(AdCampaign ad) {
    final e = DateTime.tryParse(ad.endsAt);
    if (e == null) return 0;
    final diff = e.difference(DateTime.now());
    return diff.isNegative ? 0 : diff.inDays + (diff.inSeconds % 86400 == 0 ? 0 : 1);
  }

  // ============ 1) شراء نقاط إعلانية — الدفع من جيب التاجر النقدي ============
  void _showBuyPointsDialog(BuildContext context) {
    final app = context.read<AppState>();
    final pointsCtrl = TextEditingController(text: '500');
    final priceCtrl = TextEditingController(text: '5000'); // السعر بالريال (10 ر.ي لكل نقطة)
    pointsCtrl.addListener(() {
      final pts = int.tryParse(pointsCtrl.text.trim()) ?? 0;
      priceCtrl.text = '${pts * 10}';
    });

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.stars_rounded, color: A2Z.primaryOf(context), size: 22),
            SizedBox(width: 8),
            Text('شراء نقاط إعلانية', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: pointsCtrl,
                onTap: () => selectAllOnTap(pointsCtrl),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'عدد النقاط *',
                  hintText: 'مثال: 500',
                  helperText: 'النقاط لا تُستبدل نقداً — تُستخدم للإعلانات فقط',
                  prefixIcon: Icon(Icons.stars_rounded, color: A2Z.primaryOf(context)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceCtrl,
                readOnly: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'السعر المدفوع (ر.ي) *',
                  hintText: 'مثال: 5000',
                  helperText: 'سعر النقطة 10 ر.ي — يُخصم من جيبك النقدي (YER) فوراً',
                  prefixIcon: Icon(Icons.payments_rounded, color: A2Z.primaryOf(context)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 16, color: A2Z.warnOf(context)),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'النقاط لا تُستبدل نقداً — تُستخدم للإعلانات فقط',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.warnOf(context)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
            onPressed: () async {
              final points = int.tryParse(pointsCtrl.text.trim()) ?? 0;
              final priceYer = (int.tryParse(priceCtrl.text.trim()) ?? 0) * 100; // ر.ي → هللة
              if (points <= 0) {
                toast(ctx, 'أدخل عدد نقاط صحيحاً', error: true);
                return;
              }
              if (priceYer <= 0) {
                toast(ctx, 'أدخل السعر المدفوع بالريال', error: true);
                return;
              }
              if (widget.storeId == null || app.me == null) {
                toast(ctx, 'تعذر تحديد المتجر', error: true);
                return;
              }
              final res = await app.repo.buyPoints(
                ownerId: app.me!.id,
                storeId: widget.storeId!,
                points: points,
                priceYer: priceYer,
              );
              if (!ctx.mounted) return;
              // v16.47.4: فشل الشراء يبقي الحوار مفتوحاً — التاجر يعدّل ويعيد.
              if (!res.ok) {
                toast(ctx, res.message, error: true);
                return;
              }
              Navigator.pop(ctx);
              toast(context, res.message);
              setState(_reload);
              app.bump();
            },
            child: const Text('شراء الآن', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ============ 2) إنشاء إعلان جديد — التكلفة = سعر النطاق × المدة ============
  void _showCreateAdSheet(BuildContext context, int currentBalance) {
    final app = context.read<AppState>();
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final scopeNameCtrl = TextEditingController();
    final radiusCtrl = TextEditingController();
    String scopeType = 'CITY'; // نطاق الإعلان
    int durationDays = 1; // المدة بالأيام
    String? mediaPath;
    String mediaKind = 'image';
    bool mediaBusy = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          // التكلفة الحية: سعر النطاق في اليوم × المدة
          final scopePrice = kAdScopePricePerDay[scopeType] ?? 0;
          final cost = scopePrice * durationDays;
          final affordable = currentBalance >= cost;

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.92,
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.campaign_rounded, color: A2Z.primaryOf(context), size: 24),
                      SizedBox(width: 8),
                      Text('إعلان جديد ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('إعلانك يظهر لزبائن السوق حسب النطاق والمدة المختارة',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                  const Divider(height: 24),

                  // ---- العنوان والوصف ----
                  TextField(
                    controller: titleCtrl,
                    maxLength: 90,
                    decoration: InputDecoration(
                      labelText: 'عنوان الإعلان *',
                      hintText: 'مثال: خصومات كبيرة على وجبات العشاء',
                      counterText: '',
                      prefixIcon: Icon(Icons.title_rounded, color: A2Z.primaryOf(context)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyCtrl,
                    maxLength: 200,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'نص الإعلان (وصف قصير)',
                      hintText: 'اكتب ما يعرضه متجرك الآن لجذب الزبائن',
                      counterText: '',
                      prefixIcon: Icon(Icons.description_outlined, color: A2Z.primaryOf(context)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // ---- وسائط الإعلان (صورة أو فيديو) ----
                  Text('وسائط الإعلان (صورة أو فيديو قصير اختياري):',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: A2Z.inkOf(ctx))),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: mediaBusy
                              ? null
                              : () async {
                                  setMState(() => mediaBusy = true);
                                  try {
                                    final f = await A2ZImagePick.pick(ctx, maxWidth: 1000, imageQuality: 72);
                                    if (f != null) {
                                      final bytes = await f.readAsBytes();
                                      if (bytes.length > 2 * 1024 * 1024) {
                                        if (ctx.mounted) toast(ctx, 'حجم الصورة يتجاوز 2 ميجا — اختر صورة أخف', error: true);
                                      } else {
                                        mediaPath = 'data:image/jpeg;base64,${base64Encode(bytes)}';
                                        mediaKind = 'image';
                                      }
                                    }
                                  } finally {
                                    if (ctx.mounted) setMState(() => mediaBusy = false);
                                  }
                                },
                          icon: const Icon(Icons.image_outlined, size: 18),
                          label: const Text('رفع صورة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: mediaBusy
                              ? null
                              : () async {
                                  setMState(() => mediaBusy = true);
                                  try {
                                    final f = await ImagePicker().pickVideo(
                                      source: ImageSource.gallery,
                                      maxDuration: const Duration(seconds: 30),
                                    );
                                    if (f != null) {
                                      final bytes = await f.readAsBytes();
                                      if (bytes.length > 3 * 1024 * 1024) {
                                        if (ctx.mounted) toast(ctx, 'حجم الفيديو يتجاوز 3 ميجا — اختر مقطعاً أقصر', error: true);
                                      } else {
                                        mediaPath = 'data:video/mp4;base64,${base64Encode(bytes)}';
                                        mediaKind = 'video';
                                      }
                                    }
                                  } catch (_) {
                                    if (ctx.mounted) toast(ctx, 'تعذر اختيار الفيديو من المعرض', error: true);
                                  } finally {
                                    if (ctx.mounted) setMState(() => mediaBusy = false);
                                  }
                                },
                          icon: const Icon(Icons.videocam_outlined, size: 18),
                          label: const Text('رفع فيديو', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                  if (mediaBusy) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(minHeight: 3),
                  ],
                  if (mediaPath != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: A2Z.okSoftOf(ctx),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.okOf(ctx).withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          Icon(mediaKind == 'video' ? Icons.play_circle_fill_rounded : Icons.image_rounded,
                              size: 20, color: A2Z.okOf(ctx)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              mediaKind == 'video' ? 'تم إرفاق فيديو ترويجي جاهز للنشر' : 'تم إرفاق صورة الإعلان بنجاح',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.okOf(ctx)),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setMState(() {
                              mediaPath = null;
                              mediaKind = 'image';
                            }),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // ---- نطاق الإعلان مع سعر كل نطاق باليوم ----
                  const Text('نطاق الإعلان (من يرى إعلانك):', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: scopeType,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: kAdScopeLabelAr.entries
                        .map((e) => DropdownMenuItem<String>(
                              value: e.key,
                              child: Text('${e.value} — ${kAdScopePricePerDay[e.key] ?? 0} نقطة/يوم', overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) => setMState(() => scopeType = v ?? 'CITY'),
                  ),
                  const SizedBox(height: 12),

                  // اسم النطاق (حي/مدينة/محافظة) — وطني لا يحتاج اسماً
                  if (scopeType != 'COUNTRY') ...[
                    TextField(
                      controller: scopeNameCtrl,
                      decoration: InputDecoration(
                        labelText: 'اسم النطاق *',
                        hintText: scopeType == 'DISTRICT' ? 'مثال: حي الجامعة' : 'مثال: صنعاء',
                        helperText: 'المدينة أو الحي أو المحافظة التي يظهر فيها الإعلان',
                        prefixIcon: Icon(Icons.location_on_outlined, color: A2Z.primaryOf(context)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // نصف قطر النطاق الدائري — للإعلان بالنطاق الدائري فقط
                  if (scopeType == 'RADIUS') ...[
                    TextField(
                      controller: radiusCtrl,
                      onTap: () => selectAllOnTap(radiusCtrl),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}(\.\d{0,1})?$'))],
                      decoration: InputDecoration(
                        labelText: 'نصف قطر النطاق (كم) *',
                        hintText: 'مثال: 5',
                        helperText: 'المسافة حول موقع متجرك التي يظهر فيها الإعلان',
                        prefixIcon: Icon(Icons.radar_rounded, color: A2Z.primaryOf(context)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // ---- المدة: 1 / 3 / 7 / 30 يوماً ----
                  // دورة 23 (مواصفة التوحيد #2): كانت 4 شرائح في صف غير ممدد — صارت
                  // قائمة منسدلة واحدة بصياغة جمع عربية صحيحة (يوم واحد / 3 أيام /
                  // 7 أيام / 30 يوماً) بنفس نمط قائمة النطاق أعلاها.
                  DropdownButtonFormField<int>(
                    key: ValueKey('ad-duration-$durationDays'),
                    initialValue: durationDays,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'مدة الإعلان',
                      prefixIcon: const Icon(Icons.schedule_rounded),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      for (final d in kAdDurations)
                        DropdownMenuItem(
                          value: d,
                          child: Row(
                            children: [
                              const Icon(Icons.schedule_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text(_adDurationLabel(d))),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setMState(() => durationDays = v);
                    },
                  ),
                  const SizedBox(height: 16),

                  // ---- معاينة التكلفة الحية ----
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: affordable ? A2Z.infoSoftOf(context) : A2Z.badSoftOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: affordable ? A2Z.infoOf(context).withValues(alpha: 0.35) : A2Z.destructiveOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.calculate_rounded, size: 18, color: affordable ? A2Z.primaryOf(context) : A2Z.destructiveOf(context)),
                            const SizedBox(width: 6),
                            Text(
                              'التكلفة: $cost نقطة (سعر النطاق × المدة)',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: affordable ? A2Z.primaryOf(context) : A2Z.destructiveOf(context)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'رصيدك الحالي: $currentBalance نقطة — بعد الإعلان: ${currentBalance - cost}',
                          style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)),
                        ),
                        if (!affordable)
                          Text('رصيدك غير كافٍ — اشترِ نقاطاً أولاً من أعلى الصفحة',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.destructiveOf(context))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  FilledButton.icon(
                    onPressed: () async {
                      final cleanTitle = titleCtrl.text.trim();
                      if (cleanTitle.isEmpty) {
                        toast(ctx, 'أدخل عنوان الإعلان', error: true);
                        return;
                      }
                      if (cleanTitle.length > 90) {
                        toast(ctx, 'العنوان طويل — 90 حرفاً كحد أقصى', error: true);
                        return;
                      }
                      if (bodyCtrl.text.length > 200) {
                        toast(ctx, 'الوصف طويل — 200 حرف كحد أقصى', error: true);
                        return;
                      }
                      final cleanScopeName = scopeNameCtrl.text.trim();
                      if (scopeType != 'COUNTRY' && cleanScopeName.isEmpty) {
                        toast(ctx, 'أدخل اسم النطاق (المدينة/الحي/المحافظة)', error: true);
                        return;
                      }
                      double? radiusKm;
                      if (scopeType == 'RADIUS') {
                        radiusKm = double.tryParse(radiusCtrl.text.trim());
                        if (radiusKm == null || radiusKm <= 0) {
                          toast(ctx, 'أدخل نصف قطر النطاق بالكيلومتر', error: true);
                          return;
                        }
                      }
                      if (widget.storeId == null || app.me == null) {
                        toast(ctx, 'تعذر تحديد المتجر', error: true);
                        return;
                      }

                      final res = await app.repo.saveAdCampaign(
                        ownerId: app.me!.id,
                        storeId: widget.storeId!,
                        title: cleanTitle,
                        body: bodyCtrl.text.trim(),
                        mediaPath: mediaPath,
                        mediaKind: mediaKind,
                        scopeType: scopeType,
                        scopeName: cleanScopeName,
                        radiusKm: radiusKm,
                        durationDays: durationDays,
                      );

                      if (!ctx.mounted) return;
                      // v16.47.4 (ملاحظة وكلاء الموجة الأولى): الفشل (رصيد غير
                      // كافٍ مثلاً) لا يغلق النموذج — يبقى نصّ الإعلان كاملاً
                      // أمام التاجر يصلحه أو يشتري نقاطاً ثم يعيد الإطلاق.
                      if (!res.ok) {
                        toast(ctx, res.message, error: true);
                        return;
                      }
                      Navigator.pop(ctx);
                      toast(context, res.message);
                      setState(_reload);
                      app.bump();
                    },
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: const Text('إطلاق الإعلان الآن ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    style: FilledButton.styleFrom(
                      backgroundColor: A2Z.primaryOf(context),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.hasServerSession) {
      // الجلسة المتصلة: مسار النقاط والإعلانات الخادمي المعتمد (معاينة ← تنفيذ)
      return ServerAdsPointsView(initialStoreId: widget.storeId?.toString());
    }
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: Text('يرجى تسجيل الدخول أولاً')));
    }
    if (widget.storeId == null) {
      return Scaffold(
        appBar: A2ZAppBar(title: 'الإعلانات بالنقاط'),
        body: const EmptyState(
          icon: Icons.storefront_outlined,
          title: 'لا يوجد متجر محدد',
          sub: 'سجّل منشأتك التجارية أولاً ثم عد لإنشاء إعلاناتك',
        ),
      );
    }

    return Scaffold(
      appBar: A2ZAppBar(title: 'الإعلانات بالنقاط'),
      body: FutureBuilder<List<dynamic>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر جلب بيانات الإعلانات', error: '${snap.error}', onRetry: () => setState(_reload));
          }
          if (!snap.hasData) {
            return const LoadingView(label: 'جارٍ جلب محفظة النقاط والإعلانات…');
          }

          final wallet = snap.data![0] as PointsWallet?;
          final ads = snap.data![1] as List<AdCampaign>;
          final logs = snap.data![2] as List<PointsLog>;
          final balance = wallet?.balancePoints ?? 0;
          final liveAds = ads.where((a) => a.isRunning).length;

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            children: [
              // ============ 1) بطاقة محفظة النقاط ============
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [A2Z.gradC, A2Z.gradB]),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: A2ZShadow.card(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
                            SizedBox(width: 6),
                            Text('محفظة نقاط الإعلانات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                          ],
                        ),
                        if (widget.storeName.isNotEmpty)
                          Flexible(
                            child: Text(
                              widget.storeName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 11),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$balance نقطة',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 30),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _walletStat(label: 'تم شراؤها', value: '${wallet?.totalBought ?? 0}'),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _walletStat(label: 'أُنفق على الإعلانات', value: '${wallet?.totalSpent ?? 0}'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // شراء نقاط — الدفع من جيب التاجر النقدي
                    FilledButton.icon(
                      onPressed: () => _showBuyPointsDialog(context),
                      icon: const Icon(Icons.add_circle_rounded, size: 18),
                      label: const Text('شراء نقاط', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: A2Z.primary,
                        minimumSize: const Size(double.infinity, 42),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // قاعدة النقاط — توضيح لغة واحدة للقارئ
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 16, color: A2Z.warnOf(context)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'النقاط لا تُستبدل نقداً — تُستخدم للإعلانات فقط. التكلفة = سعر النطاق في اليوم × المدة',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.warnOf(context)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ============ 2) زر إعلان جديد ============
              FilledButton.icon(
                onPressed: () => _showCreateAdSheet(context, balance),
                icon: const Icon(Icons.campaign_rounded, size: 20),
                label: const Text('إعلان جديد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primaryOf(context),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),

              // ============ 3) قائمة إعلانات المتجر ============
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('إعلاناتي:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: A2Z.inkOf(context))),
                  Text('$liveAds تعمل الآن • ${ads.length} إجمالاً',
                      style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),

              if (ads.isEmpty)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 24),
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.campaign_outlined, size: 48, color: A2Z.ink3Of(context)),
                      SizedBox(height: 12),
                      Text('لا توجد إعلانات بعد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkSoftOf(context))),
                      SizedBox(height: 6),
                      Text('اضغط على "إعلان جديد" — تُخصم نقاطك حسب النطاق والمدة وينطلق إعلانك فوراً',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                )
              else
                ...ads.map((a) => _buildAdCard(context, app, a)),
              const SizedBox(height: 8),

              // ============ 4) سجل النقاط (قسم قابل للطي) ============
              ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: A2Z.lineOf(context))),
                collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: A2Z.lineOf(context))),
                backgroundColor: A2Z.surfaceOf(context),
                collapsedBackgroundColor: A2Z.surfaceOf(context),
                title: Row(
                  children: [
                    Icon(Icons.receipt_long_rounded, size: 18, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 6),
                    Text('سجل النقاط', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                    const SizedBox(width: 8),
                    Text('(شراء وإعلانات)', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                  ],
                ),
                subtitle: Text('${logs.length} حركة', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                children: [
                  if (logs.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('لا توجد حركات نقاط بعد — اشترِ نقاطاً أو أطلق إعلاناً',
                          style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                    )
                  else
                    ...logs.map((l) => Container(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: A2Z.softBgOf(context)))),
                          child: Row(
                            children: [
                              // دلتا النقاط: + للشراء و- للإعلانات
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: l.delta >= 0 ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  l.delta >= 0 ? '+${l.delta}' : '${l.delta}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: l.delta >= 0 ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l.note ?? (l.kind == 'BUY' ? 'شراء نقاط' : 'إعلان'),
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context)),
                                    ),
                                    Text(Dates.fmtFull(l.createdAt), style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )),
                  const SizedBox(height: 8),
                ],
              ),
              const SizedBox(height: 40),
            ],
          );
        },
      ),
    );
  }

  // خانة إحصائية داخل بطاقة المحفظة
  Widget _walletStat({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
          const SizedBox(height: 4),
          Text('$value نقطة', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
        ],
      ),
    );
  }

  // ============ بطاقة إعلان واحد ============
  Widget _buildAdCard(BuildContext context, AppState app, AdCampaign ad) {
    final daysLeft = _adDaysLeft(ad);
    final String statusTone = switch (ad.status) {
      'ACTIVE' => 'ok',
      'PENDING' => 'warn',
      'PAUSED' => 'warn',
      'REJECTED' => 'bad',
      _ => 'mute',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  ad.title,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: A2Z.inkOf(context)),
                ),
              ),
              if (ad.mediaPath != null && ad.mediaPath!.isNotEmpty) ...[
                const SizedBox(width: 6),
                StatusChip(ad.mediaKind == 'video' ? 'فيديو' : 'صورة', tone: 'info', small: true),
              ],
              const SizedBox(width: 6),
              StatusChip(ad.statusLabel, tone: statusTone, small: true),
            ],
          ),
          if (ad.body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(ad.body, style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
          ],
          const SizedBox(height: 10),

          // النطاق والتواريخ والتكلفة
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: A2Z.infoSoftOf(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: A2Z.infoOf(context)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.location_on_outlined, size: 14, color: A2Z.primaryOf(context)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    ad.scopeLabel,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.primaryOf(context)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('من ${Dates.fmtDate(ad.startsAt)} إلى ${Dates.fmtDate(ad.endsAt)}',
              style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.stars_outlined, size: 13, color: A2Z.inkSoftOf(context)),
              const SizedBox(width: 4),
              Text('التكلفة: ${ad.costPoints} نقطة × ${ad.durationDays} يوم',
                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
              if (daysLeft > 0 && ad.status != 'ENDED') ...[
                const SizedBox(width: 12),
                Icon(Icons.timer_outlined, size: 13, color: A2Z.inkSoftOf(context)),
                const SizedBox(width: 4),
                Text('متبقي $daysLeft يوم', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // إحصائيات أداء الحملة الإعلانية (مشاهدات / تفاعلات / زيارات المتجر)
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    children: [
                      Text('${ad.viewsCount}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                      Text('مشاهدة', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    children: [
                      Text('${ad.clicksCount}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                      Text('تفاعل', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    children: [
                      Text('${ad.storeVisitsCount}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.primaryOf(context))),
                      Text('زيارة للمتجر', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18),

          // إيقاف الإعلان — متاح لما يعمل الآن فقط (النقاط لا تُسترد)
          // v16.21: والإيقاف المؤقت قابل للاستئناف ما دام وقته لم ينتهِ
          if (ad.isRunning) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('النقاط المنفقة لا تُسترد عند الإيقاف', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                TextButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('إيقاف الإعلان'),
                        content: const Text('هل تريد إيقاف هذا الإعلان؟ النقاط المنفقة لا تُسترد.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء')),
                          FilledButton(
                            style: FilledButton.styleFrom(
                            backgroundColor: A2Z.warnOf(context),
                            foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                          ),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('نعم، أوقفه'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      final res = await app.repo.pauseAd(storeId: widget.storeId!, adId: ad.id);
                      if (!context.mounted) return;
                      toast(context, res.message, error: !res.ok);
                      if (res.ok) {
                        setState(_reload);
                        app.bump();
                      }
                    }
                  },
                  icon: Icon(Icons.pause_circle_outline_rounded, size: 18, color: A2Z.warnOf(context)),
                  label: Text('إيقاف مؤقت', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.warnOf(context))),
                ),
              ],
            ),
          ] else if (ad.status == 'PAUSED') ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('الإعلان موقوف مؤقتاً — استأنفه ليعمل بوقته المتبقي', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                TextButton.icon(
                  onPressed: () async {
                    final res = await app.repo.resumeAd(storeId: widget.storeId!, adId: ad.id);
                    if (!context.mounted) return;
                    toast(context, res.message, error: !res.ok);
                    if (res.ok) {
                      setState(_reload);
                      app.bump();
                    }
                  },
                  icon: Icon(Icons.play_circle_fill_rounded, size: 18, color: A2Z.okOf(context)),
                  label: Text('استئناف', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.okOf(context))),
                ),
              ],
            ),
          ] else
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}
