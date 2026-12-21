// ============================================================
// A2Z HORIZON — الشاشة (١) إدخال المنتج — نظام ١-٢-٣ (v16.19)
// شاشة Scaffold مستقلة تماماً تُفتح مباشرة من بطاقة (١) في الرئيسية،
// بنفس سير عمل الملف المرجعي المحدّث A2Z_Horizon_Product_System_Updated:
//  • تبدأ باختيار رمز المنتج من شبكة الرموز الـ 15.
//  • v16.19: حقول مواصفات منفصلة لكل رمز (pills/نص/أرقام — مدة التحضير،
//    نوع اللحم، درجة الطحن، الجهد، التركيز، الأبعاد…، كما في الملف المرجعي)
//    تُحفظ في attributesJson وتظهر للزبون في جدول «المواصفات».
//  • v16.19: خيارات التجهيز المقدمة للعميل (التقطيع للحوم، حالة الطحن
//    للبهارات، نوع الخدمة للوقود) — مجموعة مجانية يراها الزبون ويختار منها.
//  • v16.19: تشكيلات حقيقية بمحاور متعددة (ملابس/أحذية: مقاس×لون،
//    أثاث: موديل×لون، إلكترونيات: سعة×لون×RAM) مع صورة خاصة لكل لون —
//    «المخزون والسعر يبدآن بصفر» ويُملآن من (٢) و(٣).
//  • سعر التكلفة NOT هنا — من الملف المرجعي المحدّث انتقل حصراً إلى
//    شاشة (٣) التسعير (للتاجر فقط) — هنا إدخال نظيف بحقول منفصلة فقط.
//  • الحقول: اسم المنتج (إجباري)، صورة المنتج (إجبارية — كاميرا/معرض
//    أو أيقونة الرمز الجاهزة)، الوصف (اختياري)،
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
  Object? _error; // دورة 22: فشل التحميل يظهر بطاقة إعادة محاولة بدل سبينر أبد

  // ---------- نموذج الإدخال ----------
  String _symbolId = 'meals';
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final List<String> _images = [];
  bool _useIcon = true; // «استخدم أيقونة جاهزة» — يجب اختيارها يدوياً الآن (لا تقبل ضمنياً)
  bool _imgBusy = false;
  bool _saving = false;
  final List<String> _sizes = [];
  final List<String> _colors = [];

  // ---------- v16.19 من الملف المرجعي المحدّث ----------
  final Map<String, String> _attrValues = {}; // قيم حقول النص/الرقم
  final Map<String, String> _attrPills = {}; // الخيار المختار لكل حقل pills
  final List<String> _preps = []; // خيارات التجهيز المفعّلة (تظهر للعميل)
  final Map<String, String> _colorImages = {}; // صورة خاصة لكل لون
  final List<String> _axis1 = []; // المحور الأول (أثاث: موديل/مقاعد — إلكترونيات: سعة)
  final List<String> _axis3 = []; // المحور الثالث (إلكترونيات: RAM)
  bool _colorImgBusy = false;

  // ---------- v16.18.3: وضع الحذف متعدد الاختيار (أعلى الشاشة) ----------
  bool _deleteMode = false;
  final Set<int> _selectedForDelete = {};

  // v16.31: ورقة التعديل الكاملة صارت مكتفيّة بذاتها (حالتها الداخلية تُبنى
  // من المنتج) — لا حقول حالة في الشاشة الأم

  /// حد الصور حسب الرمز (طلب العميل): الملابس ٦، الأحذية ٤، والبقية ٣ كما كان
  int get _maxImages {
    if (_symbolId == 'clothes') return 6;
    if (_symbolId == 'shoes') return 4;
    return 3;
  }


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
    for (final c in [_nameCtrl, _descCtrl, _serialCtrl]) {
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
    try {
      final list = await app.repo.products(sid, onlyActive: false);
      if (!mounted) return;
      setState(() {
        _products = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      // دورة 22 (معيار إغلاق الدورة): خطأ التحميل يظهر بإعادة محاولة بدل سبينر أبد
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  ProductSymbolSpec get _symbol => symbol123ById(_symbolId);

  /// hex لون معروف بالاسم من قائمة الملف المرجعي — وإلا الرمادي
  String _hexOfColor(String name) {
    for (final (n, h) in k123Colors) {
      if (n == name) return h;
    }
    return '#64748B';
  }

  // ---------- v16.19: صورة خاصة لكل لون (تتغير عند اختيار العميل للون) ----------
  Future<void> _pickColorImage(String colorName) async {
    if (_colorImgBusy) return;
    setState(() => _colorImgBusy = true);
    try {
      final f = await A2ZImagePick.pick(context, maxWidth: 800, imageQuality: 65);
      if (f == null) {
        if (mounted) setState(() => _colorImgBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 220 * 1024) {
        if (mounted) {
          setState(() => _colorImgBusy = false);
          toast(context, 'حجم الصورة كبير — اختر صورة أصغر', error: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _colorImages[colorName] = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          _colorImgBusy = false;
        });
        toast(context, 'تم رفع صورة اللون ($colorName)');
      }
    } catch (_) {
      if (mounted) setState(() => _colorImgBusy = false);
    }
  }

  // ---------- الصورة: كاميرا/معرض أو أيقونة الرمز الجاهزة ----------
  Future<void> _pickImage() async {
    if (_imgBusy || _images.length >= _maxImages) {
      toast(context, 'الحد الأقصى $_maxImages صور لهذا الرمز', warning: true);
      return;
    }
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
  /// v16.19: توليد التشكيلات من المحاور — كما في الملف المرجعي المحدّث
  /// (generateVariantsFromAxes): كل تركيبة (محور١ × لون × محور٣) بملصق
  /// «قيمة • لون • قيمة» وصورة اللون إن رُفعت. المخزون والسعر يبدآن بصفر.
  List<({Map<String, String> options, String label, String image})> _buildVariantSpecs() {
    final sym = _symbol;
    if (!sym.hasVariants) return const [];
    final a1 = sym.axis1Options.isNotEmpty ? _axis1 : _sizes; // أثاث/إلكترونيات: محورها الخاص، ملابس/أحذية: المقاسات
    final a1Key = sym.axis1Label.isNotEmpty ? sym.axis1Label : 'المقاس';
    final a3 = sym.axis3Options.isNotEmpty ? _axis3 : const <String>[];
    final out = <({Map<String, String> options, String label, String image})>[];
    final eff1 = a1.isEmpty ? <String>['قياسي'] : a1;
    final eff2 = _colors.isEmpty ? <String>['افتراضي'] : _colors;
    final eff3 = a3.isEmpty ? <String>[''] : a3;
    for (final v1 in eff1) {
      for (final v2 in eff2) {
        for (final v3 in eff3) {
          final opts = <String, String>{};
          if (v1 != 'قياسي') opts[a1Key] = v1;
          if (v2 != 'افتراضي') opts['اللون'] = v2;
          if (v3.isNotEmpty) opts[sym.axis3Label] = v3;
          final parts = [
            if (v1 != 'قياسي') v1,
            if (v2 != 'افتراضي') v2,
            if (v3.isNotEmpty) v3,
          ];
          out.add((options: opts, label: parts.isEmpty ? 'قياسي' : parts.join(' • '), image: _colorImages[v2] ?? ''));
        }
      }
    }
    return out;
  }

  /// سطر المحاور بصيغة النص القديمة — «المقاس: M, L | اللون: أسود»
  String get _variantsText {
    final sym = _symbol;
    if (!sym.hasVariants) return '';
    final parts = <String>[];
    if (_sizes.isNotEmpty) parts.add('المقاس: ${_sizes.join(', ')}');
    final a1Label = sym.axis1Label.isEmpty ? 'الموديل' : sym.axis1Label;
    if (_axis1.isNotEmpty) parts.add('$a1Label: ${_axis1.join(', ')}');
    if (_colors.isNotEmpty) parts.add('اللون: ${_colors.join(', ')}');
    final a3Label = sym.axis3Label.isEmpty ? 'RAM' : sym.axis3Label;
    if (_axis3.isNotEmpty) parts.add('$a3Label: ${_axis3.join(', ')}');
    return parts.join(' | ');
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return;
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      toast(context, 'اسم المنتج مطلوب — حرفان على الأقل', error: true);
      return;
    }
    // طلب العميل v16.18.3: يُرفض الحفظ بدون صورة —
    // إما صورة حقيقية (كاميرا/معرض) أو اختيار «أيقونة الرمز جاهزة» يدوياً.
    if (_images.isEmpty && !_useIcon) {
      toast(context, 'لا يمكن الحفظ بدون صورة — صوّر المنتج أو اختر من المعرض، أو اضغط «استخدم أيقونة الرمز جاهزة»', error: true);
      return;
    }
    // v16.19: المواصفات المنفصلة — قيم النص/الرقم + خيارات pills المختارة
    final attrs = <String, String>{};
    for (final f in _symbol.fields) {
      final pill = _attrPills[f.key];
      if (f.type == SymbolFieldType.pills) {
        if (pill != null && pill.isNotEmpty) attrs[f.key] = pill;
      } else {
        final v = (_attrValues[f.key] ?? '').trim();
        if (v.isNotEmpty) attrs[f.key] = v;
      }
    }
    final specs = _buildVariantSpecs();
    setState(() => _saving = true);
    final r = await app.repo.createSymbolProductBasics(
      ownerId: app.me!.id,
      storeId: sid,
      symbolName: _symbol.name,
      symbolEmoji: _symbol.emoji,
      defaultUnit: _symbol.defaultUnit,
      name: name,
      images: _images,
      desc: _descCtrl.text,
      barcode: _serialCtrl.text.trim(),
      sizes: _symbol.hasVariants ? List<String>.from(_sizes) : const [],
      colors: _symbol.hasVariants ? List<String>.from(_colors) : const [],
      attributes: attrs,
      prepOptions: List<String>.from(_preps),
      variantSpecs: specs,
      variantsText: _variantsText,
      stockType: _symbolId == 'meals' ? 'PREPARED' : 'STOCK',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok) {
        // تفريغ فوري لإضافة المنتج التالي (سير الملف المرجعي)
        _nameCtrl.clear();
        _descCtrl.clear();
        _serialCtrl.clear();
        _images.clear();
        _useIcon = true;
        _sizes.clear();
        _colors.clear();
        _attrValues.clear();
        _attrPills.clear();
        _preps.clear();
        _colorImages.clear();
        _axis1.clear();
        _axis3.clear();
      }
    });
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
  // v16.18.3 — الحذف متعدد الاختيار (زر أعلى الشاشة):
  // اضغط زر الحذف أعلى الشاشة → علّم المنتجات → أكّد → تُحذف دفعة واحدة.
  // ============================================================
  Future<void> _confirmBulkDelete() async {
    if (_selectedForDelete.isEmpty) {
      toast(context, 'علّم منتجاً واحداً على الأقل بالضغط على بطاقته', warning: true);
      return;
    }
    final app = context.read<AppState>();
    final names = _products.where((p) => _selectedForDelete.contains(p.id)).map((p) => p.name).take(5).join('، ');
    final extra = _selectedForDelete.length > 5 ? ' و${_selectedForDelete.length - 5} آخرين' : '';
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف ${_selectedForDelete.length} منتجاً؟',
      message: 'سيُحذف نهائياً: $names$extra. سجلات الطلبات السابقة تحتفظ باسم المنتج وسعره لحظة البيع.',
      confirmLabel: 'حذف نهائي',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_sweep_rounded,
    );
    if (!ok || !context.mounted) return;
    int done = 0;
    for (final pid in _selectedForDelete.toList()) {
      final r = await app.repo.deleteProduct(ownerId: app.me!.id, productId: pid);
      if (r.ok) done++;
    }
    if (!mounted) return;
    setState(() {
      _deleteMode = false;
      _selectedForDelete.clear();
    });
    toast(context, 'حُذف $done منتجاً', error: done == 0);
    await _reload();
  }

  void _toggleDeleteMode() {
    setState(() {
      _deleteMode = !_deleteMode;
      if (!_deleteMode) _selectedForDelete.clear();
      if (_deleteMode) {
        // الخروج من وضع التعديل إن كان مفتوحاً — وضع واحد في كل مرة
      }
    });
  }

  void _toggleDeleteMark(int id) {
    setState(() {
      if (_selectedForDelete.contains(id)) {
        _selectedForDelete.remove(id);
      } else {
        _selectedForDelete.add(id);
      }
    });
  }

  // ============================================================
  // v16.31 — التعديل الكامل (أيقونة ✏️): ورقة تحرير بكل حقول الإدخال
  // لرمز المنتج نفسه — الألوان والمقاسات والمواصفات والتجهيز والصور.
  // ============================================================
  Future<void> _openEditSheet(Product p) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierLabel: 'إغلاق',
      builder: (ctx) => _EditProductSheet(
        parent: this,
        product: p,
      ),
    );
    if (mounted) await _reload();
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
            if (_deleteMode) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: A2Z.destructiveOf(context).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text('${_selectedForDelete.length} معلَّم', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.destructiveOf(context))),
              ),
            ],
          ],
        ),
        // v16.18.3: زر الحذف انتقل لأعلى الشاشة — تعليم متعدد ثم تأكيد جماعي
        actions: [
          if (_deleteMode)
            TextButton(
              onPressed: _selectedForDelete.isEmpty ? null : _confirmBulkDelete,
              child: Text('تأكيد الحذف (${_selectedForDelete.length})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
            )
          else
            IconButton(
              tooltip: 'حذف منتجات — تعليم متعدد ثم تأكيد',
              icon: Icon(Icons.delete_sweep_rounded, size: 22, color: A2Z.destructiveOf(context)),
              onPressed: _toggleDeleteMode,
            ),
          if (_deleteMode)
            IconButton(
              tooltip: 'إلغاء وضع الحذف',
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: _toggleDeleteMode,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              // دورة 22: فشل تحميل قائمة منتجات الإدخال — بطاقة إعادة المحاولة المعتمدة
              ? ErrorRetryCard(
                  label: 'تعذر تحميل قائمة منتجات المتجر',
                  error: '$_error',
                  onRetry: _reload,
                )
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
        // ---------- شبكة الرموز الـ 15 ----------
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
                  _axis1.clear();
                  _axis3.clear();
                  _attrValues.clear();
                  _attrPills.clear();
                  _colorImages.clear();
                  // v16.19: خيارات التجهيز مفعّلة افتراضياً لكل الرمز —
                  // كما في الملف المرجعي عند إنشاء منتج جديد
                  _preps
                    ..clear()
                    ..addAll(s.prepOptions);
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
                          ? 'توليد التشكيلات مفعّل (المحاور × الألوان بصورها) — المخزون والسعر يبدآن بصفر.'
                          : 'وحدة القياس الافتراضية لهذا الرمز: ${sym.defaultUnit}${sym.id == 'fuel' ? ' (الوقود باللتر)' : sym.id == 'meat' || sym.id == 'spices' || sym.id == 'fruits' ? ' (الوزن بالكيلو)' : ''} — تُعدل في التسعير.',
                      style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context)),
                    ),
                    if (sym.fields.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('مواصفات خاصة بهذا الرمز تُدخل أدناه وتظهر للزبون في «المواصفات».', style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context))),
                      ),
                    if (sym.prepOptions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('خيارات التجهيز (${sym.prepLabel}) يراها العميل عند الشراء.', style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context))),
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
        Text('صورة المنتج * (حتى $_maxImages صور — إجبارية: صورة حقيقية أو أيقونة الرمز)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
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
                          child: Icon(Icons.close_rounded, size: 12, color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_images.length < _maxImages)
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
        // ---------- بطاقة التشكيلات (ملابس/أحذية: مقاس×لون — أثاث: موديل×لون — إلكترونيات: سعة×لون×RAM) ----------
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
                // v16.19: المحور الأول — أثاث: الموديل/عدد المقاعد، إلكترونيات: السعة، ملابس/أحذية: المقاسات
                Text(sym.axis1Label.isNotEmpty ? '${sym.axis1Label}:' : 'المقاسات المتوفرة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final v1 in (sym.axis1Options.isNotEmpty ? sym.axis1Options : (sym.isShoes ? k123ShoeSizes : k123ClothingSizes)))
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            if (sym.axis1Options.isNotEmpty) {
                              _axis1.contains(v1) ? _axis1.remove(v1) : _axis1.add(v1);
                            } else {
                              _sizes.contains(v1) ? _sizes.remove(v1) : _sizes.add(v1);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: (sym.axis1Options.isNotEmpty ? _axis1.contains(v1) : _sizes.contains(v1)) ? k123Blue : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: (sym.axis1Options.isNotEmpty ? _axis1.contains(v1) : _sizes.contains(v1)) ? k123Blue : A2Z.lineOf(context)),
                          ),
                          child: Text(v1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: (sym.axis1Options.isNotEmpty ? _axis1.contains(v1) : _sizes.contains(v1)) ? Colors.white : A2Z.inkSoftOf(context))),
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
                        onTap: () => setState(() {
                          _colors.contains(cname) ? _colors.remove(cname) : _colors.add(cname);
                          if (!_colors.contains(cname)) _colorImages.remove(cname);
                        }),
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
                // v16.19: المحور الثالث (عام لأي رمز مستقبلي — إلكترونيات
                // تركته بقرار العميل ٢٠٢٦/١٢/١٣: الرام صار حقل نص في المواصفات)
                if (sym.axis3Options.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('${sym.axis3Label}:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final v3 in sym.axis3Options)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _axis3.contains(v3) ? _axis3.remove(v3) : _axis3.add(v3)),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _axis3.contains(v3) ? k123Blue : A2Z.surfaceOf(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _axis3.contains(v3) ? k123Blue : A2Z.lineOf(context)),
                            ),
                            child: Text(v3, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _axis3.contains(v3) ? Colors.white : A2Z.inkSoftOf(context))),
                          ),
                        ),
                    ],
                  ),
                ],
                // v16.19: صورة خاصة لكل لون — تتغير تلقائياً عند اختيار العميل للون
                if (_colors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: A2Z.lineOf(context)))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('صورة خاصة لكل لون (اختياري — تتغير تلقائياً عند اختيار العميل للون):', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: A2Z.inkSoftOf(context))),
                        const SizedBox(height: 6),
                        for (final cName in _colors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Row(
                              children: [
                                if ((_colorImages[cName] ?? '').isNotEmpty)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(base64Decode(_colorImages[cName]!.split(',').last), width: 30, height: 30, fit: BoxFit.cover, gaplessPlayback: true),
                                  )
                                else
                                  Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(color: color123FromHex(_hexOfColor(cName)), shape: BoxShape.circle, border: Border.all(color: A2Z.lineOf(context))),
                                  ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(cName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)))),
                                TextButton(
                                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 30), textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                                  onPressed: _colorImgBusy ? null : () => _pickColorImage(cName),
                                  child: Text((_colorImages[cName] ?? '').isNotEmpty ? 'تغيير' : 'رفع'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                // v16.19: عدّاد التركيبات — كما في الملف المرجعي المحدّث
                if (_sizes.isNotEmpty || _axis1.isNotEmpty || _colors.isNotEmpty || _axis3.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: k123Purple.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: k123Purple.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        'سيتم إنشاء ${_buildVariantSpecs().length} تركيبة حسب الخيارات المحددة. المخزون والسعر يبدآن بصفر ولا يتم افتراض كميات غير مدخلة.',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.primaryOf(context)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        // ---------- v16.19: مواصفات الرمز (حقول منفصلة — الملف المرجعي المحدّث) ----------
        if (sym.fields.isNotEmpty) ...[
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
                Text('${sym.emoji} مواصفات ${sym.name} (حقول منفصلة وسهلة)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: k123Blue)),
                const SizedBox(height: 8),
                // الحقول النصفية (الأبعاد ثلاثة في سطر) — كالأثاث
                if (sym.fields.any((f) => f.half)) ...[
                  Row(
                    children: [
                      for (final f in sym.fields.where((f) => f.half))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(end: 4),
                            child: TextField(
                              key: ValueKey('attr-${f.key}-$_symbolId'),
                              keyboardType: f.type == SymbolFieldType.number ? TextInputType.number : null,
                              textAlign: TextAlign.center,
                              decoration: InputDecoration(
                                labelText: f.label,
                                hintText: f.placeholder,
                                border: const OutlineInputBorder(),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                              ),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                              onChanged: (v) => _attrValues[f.key] = v,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                // بقية الحقول: pills أو نص حر
                for (final f in sym.fields.where((f) => !f.half))
                  if (f.type == SymbolFieldType.pills) ...[
                    Text(f.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context))),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final opt in f.options)
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _attrPills[f.key] = opt),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _attrPills[f.key] == opt ? k123Blue : A2Z.surfaceOf(context),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _attrPills[f.key] == opt ? k123Blue : A2Z.lineOf(context)),
                              ),
                              child: Text(opt, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _attrPills[f.key] == opt ? Colors.white : A2Z.inkSoftOf(context))),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 9),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: TextField(
                        key: ValueKey('attr-${f.key}-$_symbolId'),
                        keyboardType: f.type == SymbolFieldType.number ? TextInputType.number : null,
                        decoration: InputDecoration(
                          labelText: f.label,
                          hintText: f.placeholder,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => _attrValues[f.key] = v,
                      ),
                    ),
              ],
            ),
          ),
        ],
        // ---------- v16.19: خيارات التجهيز المقدمة للعميل (لحم/بهارات/وقود) ----------
        if (sym.prepOptions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k123Emerald.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sym.prepLabel, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: k123Emerald)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final pr in sym.prepOptions)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _preps.contains(pr) ? _preps.remove(pr) : _preps.add(pr)),
                        child: Container(
                          // v16.18.4 (QA): هدف لمس ≥ 44 (كان ~29) + علامة الاختيار أيقونة بدل رمز نصي
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _preps.contains(pr) ? k123Emerald : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _preps.contains(pr) ? k123Emerald : A2Z.lineOf(context)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_preps.contains(pr)) ...[
                                const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                                const SizedBox(width: 3),
                              ],
                              Text(
                                pr,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _preps.contains(pr) ? Colors.white : A2Z.inkSoftOf(context)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('يراها العميل ويختار منها عند الشراء — مجانية (للتاجر فقط تحديدها هنا)', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
              ],
            ),
          ),
        ],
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
          // v16.18.3: في وضع الحذف → البطاقة كلها زر تعليم؛ وفي الوضع العادي أيقونة ✏️ تعديل مكان الحذف
          for (final p in _products)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _deleteMode ? () => _toggleDeleteMark(p.id) : null,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _deleteMode && _selectedForDelete.contains(p.id)
                      ? A2Z.destructiveOf(context).withValues(alpha: 0.06)
                      : A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _deleteMode && _selectedForDelete.contains(p.id)
                        ? A2Z.destructiveOf(context)
                        : _deleteMode
                            ? A2Z.destructiveOf(context).withValues(alpha: 0.25)
                            : A2Z.lineOf(context),
                    width: _deleteMode && _selectedForDelete.contains(p.id) ? 1.8 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    if (_deleteMode)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 10),
                        child: Icon(
                          _selectedForDelete.contains(p.id) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          size: 22,
                          color: _selectedForDelete.contains(p.id) ? A2Z.destructiveOf(context) : A2Z.ink3Of(context),
                        ),
                      ),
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
                          // v16.19: سطر المحاور كما في الملف المرجعي («N متغيرات» + المحاور)
                          if (p.variants.trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                p.variants,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: k123Purple),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_deleteMode)
                      const SizedBox.shrink()
                    else
                      IconButton(
                        tooltip: 'تعديل المنتج بالكامل (بياناته وصوره وتشكيلاته ومواصفاته)',
                        icon: Icon(Icons.edit_rounded, size: 18, color: k123Blue),
                        onPressed: () => _openEditSheet(p),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

// ============================================================
// v16.31 (طلب العميل «التعديل المختصر غير منطقي») — نافذة تعديل المنتج
// الكاملة: نفس حقول الإدخال في الشاشة (١) لرمز المنتج نفسه —
// الاسم والوصف والباركود والصور + بطاقة التشكيلات (المقاسات/المحاور
// والألوان بصورة كل لون) + مواصفات الرمز + خيارات التجهيز.
// تغيير المحاور/الألوان يعيد توليد التشكيلات (بتأكيد) لتبدأ من الصفر
// كما عند الإنشاء — ويبقى المخزون والسعر إن لم تتغير التشكيلات.
// ============================================================
class _EditProductSheet extends StatefulWidget {
  final _ProductEntryStep1ViewState parent;
  final Product product;
  const _EditProductSheet({required this.parent, required this.product});

  @override
  State<_EditProductSheet> createState() => _EditProductSheetState();
}

class _EditProductSheetState extends State<_EditProductSheet> {
  late final ProductSymbolSpec _sym;
  late final Product _p;

  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final List<String> _images = [];
  bool _useIcon = false; // كل الصور حُذفت → أيقونة الرمز احتياطاً
  bool _imgBusy = false;
  bool _saving = false;

  // بطاقة التشكيلات — نفس حالة شاشة الإدخال
  final List<String> _sizes = [];
  final List<String> _colors = [];
  final List<String> _axis1 = [];
  final List<String> _axis3 = [];
  final Map<String, String> _colorImages = {};
  bool _colorImgBusy = false;

  // مواصفات الرمز + التجهيز
  final Map<String, String> _attrValues = {};
  final Map<String, String> _attrPills = {};
  final List<String> _preps = [];
  // v16.31: عدد تشكيلات المنتج القائمة — للمقارنة في عدّاد التركيبات
  int _existingVariantCount = -1;
  // مجموعات الخيارات الأخرى (غير «التجهيز») محفوظة كما هي — لا يلمسها التعديل
  List<Map<String, dynamic>> _otherOptionGroups = const [];

  @override
  void initState() {
    super.initState();
    _p = widget.product;
    _sym = symbol123ForProduct(_p.emoji);
    _nameCtrl.text = _p.name;
    _descCtrl.text = _p.desc;
    _serialCtrl.text = _p.barcode;
    _images.addAll(_p.images.where((e) => e.startsWith('data:')));
    _useIcon = _images.isEmpty;
    _parseVariantsText();
    for (final photo in _p.variantPhotos) {
      if (photo.color.isNotEmpty && photo.image.startsWith('data:')) {
        _colorImages[photo.color] = photo.image;
      }
    }
    // المواصفات المحفوظة → الحقول (نص/رقم أو pills حسب نوع حقل الرمز)
    final savedAttrs = _p.attributes;
    for (final f in _sym.fields) {
      final v = savedAttrs[f.key];
      if (v == null || v.isEmpty) continue;
      if (f.type == SymbolFieldType.pills) {
        if (f.options.contains(v)) _attrPills[f.key] = v;
      } else {
        _attrValues[f.key] = v;
      }
    }
    // التجهيز من optionsJson — مجموعة بعنوان «التجهيز» أنشأتها شاشة الإدخال
    try {
      if (_p.optionsJson.trim().isNotEmpty) {
        final groups = (jsonDecode(_p.optionsJson) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final other = <Map<String, dynamic>>[];
        for (final g in groups) {
          final title = (g['title'] ?? '') as String;
          if (title == 'التجهيز') {
            final opts = (g['options'] as List? ?? []);
            for (final o in opts) {
              final n = (o is Map ? (o['name'] ?? '') : '').toString();
              if (n.isNotEmpty) _preps.add(n);
            }
          } else {
            other.add(g);
          }
        }
        _otherOptionGroups = other;
      }
    } catch (_) {}
    // v16.31: عدد التشكيلات القائمة — يُقارن بعدّاد التركيبات ليقول «الحالية»
    // بدل «ستصبح» عندما لم يتغير شيء (مقارنة نص المحاور كانت خاطئة)
    if (_sym.hasVariants) {
      Future.microtask(() async {
        final app = context.read<AppState>();
        final vs = await app.repo.variantsOf(_p.id);
        if (mounted) setState(() => _existingVariantCount = vs.length);
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _serialCtrl.dispose();
    super.dispose();
  }

  int get _maxImages {
    if (_sym.id == 'clothes') return 6;
    if (_sym.id == 'shoes') return 4;
    return 3;
  }

  /// hex لون معروف بالاسم — نفس دالة شاشة الإدخال
  String _hexOfColor(String name) {
    for (final (n, h) in k123Colors) {
      if (n == name) return h;
    }
    return '#64748B';
  }

  /// قراءة المحاور من نص المنتج «المقاس: M, L | اللون: أسود» —
  /// صيغة شاشة الإدخال نفسها (variantsText / buildVariants123).
  void _parseVariantsText() {
    final txt = _p.variants.trim();
    if (txt.isEmpty) return;
    final a1Label = _sym.axis1Label;
    final a3Label = _sym.axis3Label;
    for (final rawPart in txt.split('|')) {
      final part = rawPart.trim();
      final idx = part.indexOf(':');
      if (idx <= 0) continue;
      final label = part.substring(0, idx).trim();
      final values = part
          .substring(idx + 1)
          .split(',')
          .map((v) => v.trim())
          .where((v) => v.isNotEmpty)
          .toList();
      if (values.isEmpty) continue;
      if (label == 'المقاس') {
        _sizes.addAll(values);
      } else if (a1Label.isNotEmpty && label == a1Label) {
        _axis1.addAll(values);
      } else if (label == 'اللون') {
        _colors.addAll(values);
      } else if (a3Label.isNotEmpty && label == a3Label) {
        _axis3.addAll(values);
      } else if (label == 'الموديل' && a1Label.isNotEmpty) {
        // الإدخال يكتب عنوان محور١ الفعلي أو «الموديل» احتياطاً
        _axis1.addAll(values);
      } else if (label == 'RAM' && a3Label.isNotEmpty) {
        _axis3.addAll(values);
      }
    }
  }

  /// نفس منطق شاشة الإدخال: كل تركيبة (محور١ × لون × محور٣)
  List<({Map<String, String> options, String label, String image})> _buildVariantSpecs() {
    if (!_sym.hasVariants) return const [];
    final a1 = _sym.axis1Options.isNotEmpty ? _axis1 : _sizes;
    final a1Key = _sym.axis1Label.isNotEmpty ? _sym.axis1Label : 'المقاس';
    final a3 = _sym.axis3Options.isNotEmpty ? _axis3 : const <String>[];
    final out = <({Map<String, String> options, String label, String image})>[];
    final eff1 = a1.isEmpty ? <String>['قياسي'] : a1;
    final eff2 = _colors.isEmpty ? <String>['افتراضي'] : _colors;
    final eff3 = a3.isEmpty ? <String>[''] : a3;
    for (final v1 in eff1) {
      for (final v2 in eff2) {
        for (final v3 in eff3) {
          final opts = <String, String>{};
          if (v1 != 'قياسي') opts[a1Key] = v1;
          if (v2 != 'افتراضي') opts['اللون'] = v2;
          if (v3.isNotEmpty) opts[_sym.axis3Label] = v3;
          final parts = [
            if (v1 != 'قياسي') v1,
            if (v2 != 'افتراضي') v2,
            if (v3.isNotEmpty) v3,
          ];
          out.add((options: opts, label: parts.isEmpty ? 'قياسي' : parts.join(' • '), image: _colorImages[v2] ?? ''));
        }
      }
    }
    return out;
  }

  /// سطر المحاور بنفس صيغة الإدخال — «المقاس: M, L | اللون: أسود»
  String get _variantsText {
    if (!_sym.hasVariants) return '';
    final parts = <String>[];
    if (_sizes.isNotEmpty) parts.add('المقاس: ${_sizes.join(', ')}');
    final a1Label = _sym.axis1Label.isEmpty ? 'الموديل' : _sym.axis1Label;
    if (_axis1.isNotEmpty) parts.add('$a1Label: ${_axis1.join(', ')}');
    if (_colors.isNotEmpty) parts.add('اللون: ${_colors.join(', ')}');
    final a3Label = _sym.axis3Label.isEmpty ? 'RAM' : _sym.axis3Label;
    if (_axis3.isNotEmpty) parts.add('$a3Label: ${_axis3.join(', ')}');
    return parts.join(' | ');
  }

  Future<void> _pickImage() async {
    if (_imgBusy || _images.length >= _maxImages) {
      toast(context, 'الحد الأقصى $_maxImages صور لهذا الرمز', warning: true);
      return;
    }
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
          toast(context, 'حجم الصورة كبير — اختر صورة أصغر', error: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _images.add('data:image/jpeg;base64,${base64Encode(bytes)}');
          _useIcon = false;
          _imgBusy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  Future<void> _pickColorImage(String colorName) async {
    if (_colorImgBusy) return;
    setState(() => _colorImgBusy = true);
    try {
      final f = await A2ZImagePick.pick(context, maxWidth: 800, imageQuality: 65);
      if (f == null) {
        if (mounted) setState(() => _colorImgBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 220 * 1024) {
        if (mounted) {
          setState(() => _colorImgBusy = false);
          toast(context, 'حجم الصورة كبير — اختر صورة أخف', error: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _colorImages[colorName] = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          _colorImgBusy = false;
        });
        toast(context, 'تم رفع صورة اللون ($colorName)');
      }
    } catch (_) {
      if (mounted) setState(() => _colorImgBusy = false);
    }
  }

  Future<void> _scanSerial() async {
    final code = await scanBarcode123(context);
    if (!mounted || code == null || code.isEmpty) return;
    setState(() => _serialCtrl.text = code);
    toast(context, 'تم مسح الباركود: $code');
  }

  /// الخيارات الكاملة بعد التعديل: مجموعات أخرى كما كانت + مجموعة التجهيز الجديدة
  String get _mergedOptionsJson {
    final groups = <Map<String, dynamic>>[
      ..._otherOptionGroups,
      if (_preps.isNotEmpty)
        {
          'title': 'التجهيز',
          'required': false,
          'options': [
            for (final p in _preps) {'name': p, 'extra': 0},
          ],
        },
    ];
    return groups.isEmpty ? '' : jsonEncode(groups);
  }

  Future<void> _saveEdit() async {
    final app = context.read<AppState>();
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      toast(context, 'الاسم مطلوب — حرفان على الأقل', error: true);
      return;
    }
    if (_images.isEmpty && !_useIcon) {
      toast(context, 'لا يمكن الحفظ بدون صورة — أضف صورة أو اضغط «استخدم أيقونة الرمز»', error: true);
      return;
    }
    final imgs = _images.where((e) => e.startsWith('data:')).toList();

    // المواصفات المحدّثة
    final attrs = <String, String>{};
    for (final f in _sym.fields) {
      final pill = _attrPills[f.key];
      if (f.type == SymbolFieldType.pills) {
        if (pill != null && pill.isNotEmpty) attrs[f.key] = pill;
      } else {
        final v = (_attrValues[f.key] ?? '').trim();
        if (v.isNotEmpty) attrs[f.key] = v;
      }
    }

    final specs = _buildVariantSpecs();
    final variantsJson = _colorImages.isEmpty
        ? ''
        : jsonEncode([
            for (final c in _colors)
              if ((_colorImages[c] ?? '').isNotEmpty) {'c': c, 'i': _colorImages[c]!},
          ]);

    setState(() => _saving = true);
    final r = await app.repo.upsertProduct(
      ownerId: app.me!.id,
      storeId: _p.storeId,
      productId: _p.id,
      name: name,
      price: _p.price,
      stock: _p.stock,
      emoji: _p.emoji,
      desc: _descCtrl.text,
      category: _p.category.isNotEmpty ? _p.category : _sym.name,
      unit: _p.unit,
      barcode: _serialCtrl.text.trim(),
      costPrice: _p.costPrice,
      imagesJson: imgs.isEmpty ? '' : jsonEncode(imgs),
      variants: _variantsText,
      variantsJson: variantsJson,
      attributesJson: attrs.isEmpty ? '' : jsonEncode(attrs),
      optionsJson: _mergedOptionsJson,
      // v16.31: ورقة التعديل لا تلمس التسعير — منتجات الخطوة ١ (سعر ٠) تُعدَّل
      // بياناتها ويبقى التسعير لشاشة (٣)
      skipPricingValidation: true,
    );
    if (!mounted) return;

    // مزامنة التشكيلات إن كان رمز المنتج بتشكيلات
    String syncMsg = '';
    if (_sym.hasVariants && r.ok) {
      final sync = await app.repo.syncSymbolProductVariants(
        ownerId: app.me!.id,
        productId: _p.id,
        variantSpecs: specs,
      );
      if (!mounted) return;
      if (!sync.ok && sync.message.startsWith('CHANGED:')) {
        // المحاور تغيّرت — إعادة التوليد تتطلب تأكيد التاجر (المخزون/السعر يُصفّران)
        final newCount = sync.message.split(':')[1];
        final ok = await A2ZDialogs.confirm(
          context,
          title: 'تغيّرت التشكيلات',
          message: 'اختيارات المحاور/الألوان تغيّرت ($newCount تركيبة جديدة). إعادة التوليد تُصفّر مخزون وسعر التشكيلات القديمة — تُملأ من شاشتي (٢) الكميات و(٣) التسعير.',
          confirmLabel: 'إعادة التوليد',
          cancelLabel: 'تراجع',
          danger: true,
        );
        if (ok) {
          final regen = await app.repo.syncSymbolProductVariants(
            ownerId: app.me!.id,
            productId: _p.id,
            variantSpecs: specs,
            regenerate: true,
          );
          syncMsg = regen.message;
        } else {
          // رفض — لا إعادة توليد، والنص الجديد للمحاور المختارة يُحفظ كما هو
          syncMsg = 'حُفظت بيانات المنتج — التشكيلات القديمة بقيت كما هي';
        }
      } else {
        syncMsg = sync.message;
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (r.ok) {
      Navigator.of(context).pop();
      toast(context, syncMsg.isEmpty ? 'حُفظ تعديل «$name»' : syncMsg);
      await widget.parent._reload();
    } else {
      toast(context, r.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sym = _sym;
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, top: 16, left: 16, right: 16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------- الترويسة ----------
            Row(
              children: [
                Text(sym.emoji, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('تعديل المنتج — ${_p.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                ),
                IconButton(
                  tooltip: 'إغلاق نافذة التعديل',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // لافتة الرمز (نفس معلومات شاشة الإدخال)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: k123Blue.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: k123Blue.withValues(alpha: 0.30)),
              ),
              child: Text(
                'الرمز: ${sym.name} — الوحدة: ${_p.unit}${sym.hasVariants ? ' • منتج بتشكيلات (المحاور والألوان أدناه)' : ''}',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context)),
              ),
            ),
            const SizedBox(height: 12),
            // ---------- الاسم ----------
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'اسم المنتج *', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 10),
            // ---------- الوصف ----------
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'الوصف (اختياري)', hintText: 'وصف قصير يراه الزبون', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 10),
            // ---------- الباركود ----------
            TextField(
              controller: _serialCtrl,
              decoration: InputDecoration(
                labelText: 'الباركود / الرقم التسلسلي',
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
            const SizedBox(height: 12),
            // ---------- الصور ----------
            Text('صور المنتج (${_images.length}/$_maxImages — ملابس ٦، أحذية ٤، البقية ٣)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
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
                              child: Icon(Icons.close_rounded, size: 12, color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_images.length < _maxImages)
                  InkWell(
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
                const SizedBox(width: 8),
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
            // ---------- بطاقة التشكيلات (نفس شاشة الإدخال) ----------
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
                    Text(sym.axis1Label.isNotEmpty ? '${sym.axis1Label}:' : 'المقاسات المتوفرة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final v1 in (sym.axis1Options.isNotEmpty ? sym.axis1Options : (sym.isShoes ? k123ShoeSizes : k123ClothingSizes)))
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() {
                              if (sym.axis1Options.isNotEmpty) {
                                _axis1.contains(v1) ? _axis1.remove(v1) : _axis1.add(v1);
                              } else {
                                _sizes.contains(v1) ? _sizes.remove(v1) : _sizes.add(v1);
                              }
                            }),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: (sym.axis1Options.isNotEmpty ? _axis1.contains(v1) : _sizes.contains(v1)) ? k123Blue : A2Z.surfaceOf(context),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: (sym.axis1Options.isNotEmpty ? _axis1.contains(v1) : _sizes.contains(v1)) ? k123Blue : A2Z.lineOf(context)),
                              ),
                              child: Text(v1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: (sym.axis1Options.isNotEmpty ? _axis1.contains(v1) : _sizes.contains(v1)) ? Colors.white : A2Z.inkSoftOf(context))),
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
                            onTap: () => setState(() {
                              _colors.contains(cname) ? _colors.remove(cname) : _colors.add(cname);
                              if (!_colors.contains(cname)) _colorImages.remove(cname);
                            }),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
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
                    if (sym.axis3Options.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text('${sym.axis3Label}:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final v3 in sym.axis3Options)
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() => _axis3.contains(v3) ? _axis3.remove(v3) : _axis3.add(v3)),
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 44),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _axis3.contains(v3) ? k123Blue : A2Z.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _axis3.contains(v3) ? k123Blue : A2Z.lineOf(context)),
                                ),
                                child: Text(v3, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _axis3.contains(v3) ? Colors.white : A2Z.inkSoftOf(context))),
                              ),
                            ),
                        ],
                      ),
                    ],
                    // صورة خاصة لكل لون
                    if (_colors.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.only(top: 8),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: A2Z.lineOf(context)))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('صورة خاصة لكل لون (اختياري — تتغير تلقائياً عند اختيار العميل للون):', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: A2Z.inkSoftOf(context))),
                            const SizedBox(height: 6),
                            for (final cName in _colors)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Row(
                                  children: [
                                    if ((_colorImages[cName] ?? '').isNotEmpty)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.memory(base64Decode(_colorImages[cName]!.split(',').last), width: 30, height: 30, fit: BoxFit.cover, gaplessPlayback: true),
                                      )
                                    else
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(color: color123FromHex(_hexOfColor(cName)), shape: BoxShape.circle, border: Border.all(color: A2Z.lineOf(context))),
                                      ),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(cName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)))),
                                    TextButton(
                                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 44), textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                                      onPressed: _colorImgBusy ? null : () => _pickColorImage(cName),
                                      child: Text((_colorImages[cName] ?? '').isNotEmpty ? 'تغيير' : 'رفع'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    // عدّاد التركيبات
                    if (_sizes.isNotEmpty || _axis1.isNotEmpty || _colors.isNotEmpty || _axis3.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: k123Purple.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: k123Purple.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            _existingVariantCount == _buildVariantSpecs().length
                                ? 'التركيبات الحالية ($_existingVariantCount) — المخزون والسعر المحفوظان في (٢) و(٣) يبقيان ما لم تغيّر الخيارات.'
                                : 'ستصبح ${_buildVariantSpecs().length} تركيبة بعد الحفظ — تغيير الخيارات يعيد توليدها بمخزون وسعر من الصفر (بتأكيد).',
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.primaryOf(context)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            // ---------- مواصفات الرمز ----------
            if (sym.fields.isNotEmpty) ...[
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
                    Text('${sym.emoji} مواصفات ${sym.name} (حقول منفصلة وسهلة)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: k123Blue)),
                    const SizedBox(height: 8),
                    if (sym.fields.any((f) => f.half)) ...[
                      Row(
                        children: [
                          for (final f in sym.fields.where((f) => f.half))
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(end: 4),
                                child: TextField(
                                  key: ValueKey('attr-${f.key}-edit'),
                                  keyboardType: f.type == SymbolFieldType.number ? TextInputType.number : null,
                                  textAlign: TextAlign.center,
                                  decoration: InputDecoration(
                                    labelText: f.label,
                                    hintText: f.placeholder,
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                                  ),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                  onChanged: (v) => _attrValues[f.key] = v,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    for (final f in sym.fields.where((f) => !f.half))
                      if (f.type == SymbolFieldType.pills) ...[
                        Text(f.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context))),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final opt in f.options)
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() => _attrPills[f.key] = opt),
                                child: Container(
                                  constraints: const BoxConstraints(minHeight: 44),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: _attrPills[f.key] == opt ? k123Blue : A2Z.surfaceOf(context),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: _attrPills[f.key] == opt ? k123Blue : A2Z.lineOf(context)),
                                  ),
                                  child: Text(opt, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _attrPills[f.key] == opt ? Colors.white : A2Z.inkSoftOf(context))),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 9),
                      ] else
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: TextField(
                            key: ValueKey('attr-${f.key}-edit'),
                            keyboardType: f.type == SymbolFieldType.number ? TextInputType.number : null,
                            decoration: InputDecoration(
                              labelText: f.label,
                              hintText: f.placeholder,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (v) => _attrValues[f.key] = v,
                          ),
                        ),
                  ],
                ),
              ),
            ],
            // ---------- خيارات التجهيز ----------
            if (sym.prepOptions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: k123Emerald.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sym.prepLabel, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: k123Emerald)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final pr in sym.prepOptions)
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _preps.contains(pr) ? _preps.remove(pr) : _preps.add(pr)),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _preps.contains(pr) ? k123Emerald : A2Z.surfaceOf(context),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _preps.contains(pr) ? k123Emerald : A2Z.lineOf(context)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_preps.contains(pr)) ...[
                                    const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                                    const SizedBox(width: 3),
                                  ],
                                  Text(
                                    pr,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _preps.contains(pr) ? Colors.white : A2Z.inkSoftOf(context)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('يراها العميل ويختار منها عند الشراء — مجانية (للتاجر فقط تحديدها هنا)', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (_p.costPrice > 0)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: k123Blue.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(10)),
                child: Text('سعر التكلفة الحالي: ${Money.fmt(_p.costPrice)} — يُعدَّل من شاشة (٣) التسعير', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: k123Blue, minimumSize: const Size(0, 46)),
              onPressed: _saving ? null : _saveEdit,
              icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded, size: 18),
              label: const Text('حفظ التعديلات', style: TextStyle(fontSize: 13.5)),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
