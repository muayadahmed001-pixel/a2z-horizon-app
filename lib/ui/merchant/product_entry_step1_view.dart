// ============================================================
// A2Z HORIZON — الشاشة (١) إدخال المنتج — نظام ١-٢-٣ (v16.17.1)
// شاشة Scaffold مستقلة تماماً تُفتح مباشرة من بطاقة (١) في الرئيسية،
// بنفس سير عمل الملف المرجعي a2z_123_prototype.html:
//  • تبدأ باختيار رمز المنتج من شبكة الرموز الـ 12.
//  • الحقول الإضافية تتغير تلقائياً حسب الرمز (الملابس والأحذية تُظهر
//    المقاسات والألوان؛ الجزارة والبهارات تضبط الوحدة على كيلو؛ الوقود على لتر).
//  • الحقول: اسم المنتج (إجباري)، صورة المنتج (إجبارية — كاميرا/معرض
//    أو أيقونة الرمز الجاهزة)، سعر التكلفة (اختياري)، الوصف (اختياري)،
//    الباركود/الرقم التسلسلي (اختياري مع زر مسح بالكاميرا).
//  • «حفظ المنتج»: يُحفظ وتُفرّغ الحقول فوراً لإضافة المنتج التالي،
//    والمنتج يظهر تلقائياً في شاشتي (٢) و(٣) لأنه يُقرأ من القاعدة نفسها.
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/product_symbols.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';
import 'step123_shared.dart';

class ProductEntryStep1View extends StatefulWidget {
  final int? initialStoreId;
  final String? presetSymbolId; // عند الفتح من قسم رمز محدد
  const ProductEntryStep1View({super.key, this.initialStoreId, this.presetSymbolId});

  @override
  State<ProductEntryStep1View> createState() => _ProductEntryStep1ViewState();
}

class _ProductEntryStep1ViewState extends State<ProductEntryStep1View> {
  int? _storeId;
  List<Product> _products = [];
  bool _loading = true;

  // ---------- نموذج الإدخال ----------
  String _symbolId = 'meals';
  final _nameCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final List<String> _images = [];
  bool _useIcon = true; // «استخدام أيقونة جاهزة» — تُحقن صورة المنتج افتراضياً
  bool _imgBusy = false;
  bool _saving = false;
  final List<String> _sizes = [];
  final List<String> _colors = [];

  @override
  void initState() {
    super.initState();
    if (widget.presetSymbolId != null && kProductSymbols.any((e) => e.id == widget.presetSymbolId)) {
      _symbolId = widget.presetSymbolId!;
    }
    _bootstrap();
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _costCtrl, _descCtrl, _serialCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final app = context.read<AppState>();
    int? sid = widget.initialStoreId;
    if (sid == null) {
      try {
        final stores = await app.repo.myStores(app.me!.id);
        if (stores.isNotEmpty) sid = stores.first.id;
      } catch (_) {}
    }
    if (!mounted) return;
    _storeId = sid;
    await _reload();
  }

  Future<void> _reload() async {
    final sid = _storeId;
    if (sid == null) return;
    final app = context.read<AppState>();
    final list = await app.repo.products(sid, onlyActive: false);
    if (!mounted) return;
    setState(() {
      _products = list;
      _loading = false;
    });
  }

  ProductSymbolSpec get _symbol => symbol123ById(_symbolId);

  // ---------- الصورة: كاميرا/معرض أو أيقونة الرمز الجاهزة ----------
  Future<void> _pickImage() async {
    if (_imgBusy || _images.length >= 3) return;
    setState(() => _imgBusy = true);
    try {
      final f = await A2ZImagePick.pick(context, maxWidth: 800, imageQuality: 65);
      if (f == null) {
        if (mounted) setState(() => _imgBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 220 * 1024) {
        if (mounted) {
          setState(() => _imgBusy = false);
          toast(context, 'حجم الصورة كبير — اختر صورة أصغر أو صوّر بإضاءة أفضل', error: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _images.add('data:image/jpeg;base64,${base64Encode(bytes)}');
          _useIcon = false; // الصورة الحقيقية تتقدم على الأيقونة
          _imgBusy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  // ---------- حفظ المنتج: حفظ + تفريغ فوري للحقول ----------
  Future<void> _save() async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return;
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      toast(context, 'اسم المنتج مطلوب — حرفان على الأقل', error: true);
      return;
    }
    if (_images.isEmpty && !_useIcon) {
      toast(context, 'صورة المنتج مطلوبة — صوّر المنتج أو اختر من المعرض أو استخدم أيقونة الرمز', error: true);
      return;
    }
    final costText = _costCtrl.text.trim();
    var cost = 0;
    if (costText.isNotEmpty) {
      cost = Money.parseCur(costText);
      if (cost <= 0) {
        toast(context, 'سعر التكلفة: أدخل رقماً صحيحاً أكبر من صفر أو اتركه فارغاً', error: true);
        return;
      }
    }
    setState(() => _saving = true);
    final r = await app.repo.createSymbolProductBasics(
      ownerId: app.me!.id,
      storeId: sid,
      symbolName: _symbol.name,
      symbolEmoji: _symbol.emoji,
      defaultUnit: _symbol.defaultUnit,
      name: name,
      images: _images,
      costPrice: cost,
      desc: _descCtrl.text,
      barcode: _serialCtrl.text.trim(),
      sizes: _symbol.hasVariants ? List<String>.from(_sizes) : const [],
      colors: _symbol.hasVariants ? List<String>.from(_colors) : const [],
      stockType: _symbolId == 'meals' ? 'PREPARED' : 'STOCK',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok) {
        // تفريغ فوري لإضافة المنتج التالي (سير الملف المرجعي)
        _nameCtrl.clear();
        _costCtrl.clear();
        _descCtrl.clear();
        _serialCtrl.clear();
        _images.clear();
        _useIcon = true;
        _sizes.clear();
        _colors.clear();
      }
    });
    toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  Future<void> _deleteProduct(Product p) async {
    final app = context.read<AppState>();
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف المنتج؟',
      message: 'سيُحذف «${p.name}» نهائياً من متجرك. سجلات الطلبات السابقة تحتفظ باسمه وسعره لحظة البيع.',
      confirmLabel: 'حذف نهائي',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !context.mounted) return;
    final r = await app.repo.deleteProduct(ownerId: app.me!.id, productId: p.id);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  Future<void> _scanSerial() async {
    final code = await scanBarcode123(context);
    if (!mounted || code == null || code.isEmpty) return;
    _serialCtrl.text = code;
    toast(context, 'تم مسح الباركود: $code');
  }

  // ============================================================
  // الواجهة — Scaffold مستقلة بذاتها
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(color: k123Blue, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const Text('١', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            const Text('إدخال المنتج', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _storeId == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('لا يوجد متجر تاجر محدد — افتح الشاشة من بوابة التاجر',
                        textAlign: TextAlign.center, style: TextStyle(color: A2Z.ink3Of(context))),
                  ),
                )
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final sym = _symbol;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        // ---------- شبكة الرموز الـ 12 ----------
        Text('اختر رمز المنتج *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.92,
          children: [
            for (final s in kProductSymbols)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() {
                  _symbolId = s.id;
                  _sizes.clear();
                  _colors.clear();
                }),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: s.id == _symbolId ? k123Blue.withValues(alpha: 0.08) : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: s.id == _symbolId ? k123Blue : A2Z.lineOf(context), width: s.id == _symbolId ? 1.8 : 1),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(s.emoji, style: const TextStyle(fontSize: 22, height: 1.1)),
                      const SizedBox(height: 4),
                      Text(s.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.2, color: s.id == _symbolId ? k123Blue : A2Z.inkOf(context))),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // ---------- اللافتة الذكية: تتغير مع الرمز ----------
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: k123Blue.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: k123Blue.withValues(alpha: 0.30)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(sym.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الرمز المختار: ${sym.name}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text(
                      sym.hasVariants
                          ? 'تم تفعيل حقول الألوان والمقاسات تلقائياً لهذا الرمز.'
                          : 'وحدة القياس الافتراضية لهذا الرمز: ${sym.defaultUnit}${sym.id == 'fuel' ? ' (الوقود باللتر)' : sym.id == 'meat' || sym.id == 'fish' || sym.id == 'spices' || sym.id == 'fruits' ? ' (الوزن بالكيلو)' : ''} — تُعدل في التسعير.',
                      style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // ---------- نموذج بيانات المنتج ----------
        Text('بيانات المنتج (${sym.emoji} ${sym.name})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkSoftOf(context))),
        const SizedBox(height: 8),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(labelText: 'اسم المنتج *', hintText: 'مثال: مندي دجاج بلدي', border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 10),
        // ---------- صورة المنتج (إجبارية: صورة حقيقية أو أيقونة الرمز) ----------
        Text('صورة المنتج *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_images.isEmpty && _useIcon)
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: k123Blue.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: k123Blue, width: 1.8),
                ),
                child: Text(sym.emoji, style: const TextStyle(fontSize: 26)),
              ),
            for (var i = 0; i < _images.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(base64Decode(_images[i].split(',').last), width: 60, height: 60, fit: BoxFit.cover, gaplessPlayback: true),
                    ),
                    PositionedDirectional(
                      end: -6,
                      top: -6,
                      child: InkWell(
                        onTap: () => setState(() {
                          _images.removeAt(i);
                          if (_images.isEmpty) _useIcon = true;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(color: A2Z.warnOf(context), shape: BoxShape.circle),
                          child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_images.length < 3)
              Padding(
                padding: EdgeInsetsDirectional.only(start: _images.isEmpty && _useIcon ? 8 : 0),
                child: InkWell(
                  onTap: _imgBusy ? null : _pickImage,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: k123Blue.withValues(alpha: 0.5), width: 1.5),
                    ),
                    child: _imgBusy
                        ? const SizedBox(width: 20, height: 20, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                        : Icon(Icons.add_a_photo_rounded, size: 22, color: k123Blue),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            // «استخدام أيقونة جاهزة» من الملف المرجعي
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() {
                  _images.clear();
                  _useIcon = true;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: _useIcon ? k123Blue.withValues(alpha: 0.06) : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _useIcon ? k123Blue : A2Z.lineOf(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(sym.emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Flexible(child: Text('استخدام أيقونة الرمز جاهزة', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _useIcon ? k123Blue : A2Z.inkSoftOf(context)))),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        // ---------- بطاقة المقاسات والألوان (رموز الموضة تلقائياً) ----------
        if (sym.hasVariants) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k123Blue.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('المقاسات المتوفرة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final sz in (sym.isShoes ? k123ShoeSizes : k123ClothingSizes))
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _sizes.contains(sz) ? _sizes.remove(sz) : _sizes.add(sz)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _sizes.contains(sz) ? k123Blue : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _sizes.contains(sz) ? k123Blue : A2Z.lineOf(context)),
                          ),
                          child: Text(sz, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _sizes.contains(sz) ? Colors.white : A2Z.inkSoftOf(context))),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('الألوان المتوفرة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (cname, hex) in k123Colors)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _colors.contains(cname) ? _colors.remove(cname) : _colors.add(cname)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: _colors.contains(cname) ? k123Blue.withValues(alpha: 0.08) : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _colors.contains(cname) ? k123Blue : A2Z.lineOf(context)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: color123FromHex(hex),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: A2Z.lineOf(context)),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(cname, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _colors.contains(cname) ? k123Blue : A2Z.inkSoftOf(context))),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        TextField(
          controller: _costCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'سعر التكلفة (اختياري)', hintText: 'تكلفة الشراء أو التحضير', border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _descCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'الوصف (اختياري)', hintText: 'وصف قصير يراه الزبون', border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _serialCtrl,
          decoration: InputDecoration(
            labelText: 'الباركود / الرقم التسلسلي (اختياري)',
            hintText: 'اتركه فارغاً ليُولَّد تلقائياً — التكرار يُرفض',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              tooltip: 'مسح الباركود بالكاميرا',
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              onPressed: _scanSerial,
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: k123Blue, minimumSize: const Size(0, 46)),
          onPressed: _saving ? null : _save,
          icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded, size: 18),
          label: const Text('حفظ المنتج', style: TextStyle(fontSize: 13.5)),
        ),
        const SizedBox(height: 4),
        Text('يُحفظ المنتج وتُفرّغ الحقول فوراً لإضافة المنتج التالي — ويظهر تلقائياً في شاشتي (٢) الكميات و(٣) التسعير', style: TextStyle(fontSize: 10, height: 1.5, color: A2Z.ink3Of(context))),
        // ---------- المنتجات المضافة ----------
        const SizedBox(height: 16),
        Text('المنتجات المضافة (${_products.length})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkSoftOf(context))),
        const SizedBox(height: 8),
        if (_products.isEmpty)
          Banner123(
            title: 'لا توجد منتجات بعد',
            sub: 'أضف أول منتج بالنموذج أعلاه — واصل الإدخال المتتالٍ دون الخروج من الشاشة.',
            color: k123Blue,
          )
        else
          for (final p in _products)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Row(
                children: [
                  ProductThumb123(product: p),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 3),
                        Text(
                          '${symbol123ForProduct(p.emoji).emoji} ${p.category.isNotEmpty ? p.category : symbol123ForProduct(p.emoji).name} • الوحدة: ${p.unit}${p.barcode.isNotEmpty ? ' • #${p.barcode}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: Icon(Icons.delete_outline_rounded, size: 18, color: A2Z.destructiveOf(context)),
                    onPressed: () => _deleteProduct(p),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
