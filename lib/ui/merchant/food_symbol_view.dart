// ============================================================
// A2Z HORIZON — رمز الطعام 🍔 (v16.16)
// ثلاث خطوات مستقلة، كل خطوة تحفظ بياناتها بذاتها (اتفاق العميل 10/12):
// ① إدخال المنتجات — الاسم + الصورة + سعر التكلفة إجبارية، الوصف اختياري،
//    وإضافة عدة منتجات متتالية دون الخروج من الشاشة.
// ② الكميات والفئات — وحدة البيع لكل منتج (وجبة/صحن/نفر/حبة + نصف وحدة)،
//    الكمية اختيارية (فارغة = متاح دائماً)، الفئة اختيارية، أقل كمية للطلب.
// ③ التسعير — كل الأسعار بوحدة البيع، مستويات البيع كما هي حرفياً
//    (تجزئة / جملة / جملة الجملة / طلب سعر خاص)، وتغيير الوحدة بعد
//    التسعير يصفّر الأسعار مع تنبيه واضح.
// لا حقل «أقل سعر مسموح به» — مؤجل باتفاق العميل. لا يلمس هذا الملف
// أي معالج أو قسم أو منتج موجود — يعمل على قسم رمز الطعام حصراً.
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';

/// وحدات رمز الطعام المعتمدة (اتفاق العميل: وجبة افتراضية + صحن + نفر + حبة)
/// — قائمة قابلة للتوسعة بوحدات مخصصة مستقبلاً
const List<String> kFoodUnits = ['وجبة', 'صحن', 'نفر', 'حبة'];

/// حفظ الكميات والفئة لمنتج — يعيد (نجاح، رسالة)
typedef FoodSaveLogistics = Future<(bool, String)> Function({
  required String unit,
  required double unitStep,
  double? qtyUnits,
  double? minOrderUnits,
  int? categoryId,
  required bool resetPrices,
});

/// حفظ التسعير لمنتج — القيم بالخطوات بعد التحويل من سعر الوحدة
typedef FoodSavePricing = Future<(bool, String)> Function({
  required int retailStepPrice,
  required int wholesalePrice,
  required int wholesaleMinSteps,
  required int bulkPrice,
  required int bulkMinSteps,
  required bool special,
});

/// إضافة فئة جديدة لرمز الطعام — يعيد (نجاح، رسالة، معرف الفئة)
typedef FoodAddCategory = Future<(bool, String, int?)> Function(String name);

class FoodSymbolView extends StatefulWidget {
  final int? initialStoreId;
  // v16.16.2 — قسم غذائي محدد (فتح من شاشة منتجات القسم الغذائي) —
  // يُستخدم مباشرة بدل قسم رمز الطعام الافتراضي، والفئات الافتراضية تُكمل ما ينقصه
  final int? presetSectionId;
  const FoodSymbolView({super.key, this.initialStoreId, this.presetSectionId});

  @override
  State<FoodSymbolView> createState() => _FoodSymbolViewState();
}

class _FoodSymbolViewState extends State<FoodSymbolView> {
  int _tab = 0;
  int? _storeId;
  int? _sectionId;
  List<Product> _products = [];
  List<ProductCategory> _categories = [];
  bool _loading = true;
  final List<String> _sessionAdded = [];

  // ---------- نموذج الخطوة ① ----------
  final _nameCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final List<String> _images = [];
  bool _imgBusy = false;
  bool _saving = false;

  // ---------- بحث الخطوة ③ ----------
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _costCtrl, _descCtrl, _serialCtrl, _searchCtrl]) {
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
    if (sid == null) {
      setState(() => _loading = false);
      return;
    }
    _storeId = sid;
    if (widget.presetSectionId != null) {
      // فتح من قسم غذائي محدد: تحقق أنه يخص هذا المتجر ثم استخدمه كما هو
      final rows = await app.repo.sectionsOfStore(sid);
      final match = rows.where((s) => s.id == widget.presetSectionId).toList();
      if (match.isNotEmpty) {
        _sectionId = widget.presetSectionId;
        await app.repo.ensureFoodSymbolCategories(ownerId: app.me!.id, storeId: sid, sectionId: _sectionId!);
        await _reload();
        return;
      }
    }
    // قسم رمز الطعام يُنشأ مرة واحدة عند أول استخدام — لا يلمس الأقسام الحالية
    _sectionId = await app.repo.ensureFoodSymbolSection(ownerId: app.me!.id, storeId: sid);
    await app.repo.ensureFoodSymbolCategories(ownerId: app.me!.id, storeId: sid, sectionId: _sectionId!);
    await _reload();
  }

  Future<void> _reload() async {
    final sid = _storeId, sec = _sectionId;
    if (sid == null || sec == null) return;
    final app = context.read<AppState>();
    final results = await Future.wait([
      app.repo.productsBySection(sid, sec, onlyActive: false),
      app.repo.categoriesOfStore(sid, sectionId: sec),
    ]);
    if (!mounted) return;
    setState(() {
      _products = results[0] as List<Product>;
      _categories = results[1] as List<ProductCategory>;
      _loading = false;
    });
  }

  // ============================================================
  // الخطوة ① — إدخال المنتجات (حفظ مستقل + إضافة متتالية)
  // ============================================================

  Future<void> _pickImage() async {
    if (_imgBusy) return;
    setState(() => _imgBusy = true);
    try {
      // v16.16.1: ورقة اختيار المصدر — الكاميرا أو المعرض (طلب العميل)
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
          _imgBusy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  Future<void> _saveBasics() async {
    final app = context.read<AppState>();
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      toast(context, 'اسم المنتج مطلوب', error: true);
      return;
    }
    if (_images.isEmpty) {
      toast(context, 'صورة المنتج مطلوبة — صوّر المنتج أو اختر من المعرض', error: true);
      return;
    }
    final cost = Money.parseCur(_costCtrl.text);
    if (cost <= 0) {
      toast(context, 'سعر التكلفة مطلوب — أدخل تكلفة تحضير أو شراء المنتج', error: true);
      return;
    }
    final sid = _storeId, sec = _sectionId;
    if (sid == null || sec == null) return;
    // الرقم التسلسلي: يُولَّد تلقائياً إذا تُرك فارغاً — قابل للتعديل اليدوي لاحقاً
    var serial = _serialCtrl.text.trim();
    if (serial.isEmpty) serial = 'A2Z${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
    setState(() => _saving = true);
    final r = await app.repo.createFoodProductBasics(
      ownerId: app.me!.id,
      storeId: sid,
      sectionId: sec,
      name: name,
      images: _images,
      costPrice: cost,
      desc: _descCtrl.text,
      barcode: serial,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok) {
        _sessionAdded.insert(0, name);
        _nameCtrl.clear();
        _costCtrl.clear();
        _descCtrl.clear();
        _serialCtrl.clear();
        _images.clear();
      }
    });
    toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  // ============================================================
  // الخطوة ② — رد الحفظ (المنطق في المستودع، الواجهة تُجمّع القيم)
  // ============================================================

  Future<(bool, String)> _saveLogistics(Product p,
      {required String unit, required double unitStep, double? qtyUnits, double? minOrderUnits, int? categoryId, required bool resetPrices}) async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return (false, 'لا يوجد متجر محدد');
    final r = await app.repo.saveFoodProductLogistics(
      ownerId: app.me!.id,
      storeId: sid,
      productId: p.id,
      unit: unit,
      unitStep: unitStep,
      qtyUnits: qtyUnits,
      minOrderUnits: minOrderUnits,
      categoryId: categoryId,
      resetPrices: resetPrices,
    );
    if (r.ok) await _reload();
    return (r.ok, r.message);
  }

  Future<(bool, String, int?)> _addCategory(String name) async {
    final app = context.read<AppState>();
    final sid = _storeId, sec = _sectionId;
    if (sid == null || sec == null) return (false, 'لا يوجد متجر محدد', null);
    final r = await app.repo.upsertCategory(ownerId: app.me!.id, storeId: sid, sectionId: sec, name: name);
    if (r.ok) await _reload();
    return (r.ok, r.message, r.entityId);
  }

  // ============================================================
  // الخطوة ③ — رد الحفظ
  // ============================================================

  Future<(bool, String)> _savePricing(Product p,
      {required int retailStepPrice, required int wholesalePrice, required int wholesaleMinSteps, required int bulkPrice, required int bulkMinSteps, required bool special}) async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return (false, 'لا يوجد متجر محدد');
    final r = await app.repo.saveFoodProductPricing(
      ownerId: app.me!.id,
      storeId: sid,
      productId: p.id,
      price: retailStepPrice,
      wholesalePrice: wholesalePrice,
      wholesaleMinQty: wholesaleMinSteps,
      bulkPrice: bulkPrice,
      bulkMinQty: bulkMinSteps,
      isSpecialPrice: special,
    );
    if (r.ok) await _reload();
    return (r.ok, r.message);
  }

  // ============================================================
  // الواجهة
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الطعام والوجبات 🍔')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _storeId == null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('لا يوجد متجر تاجر محدد — افتح الشاشة من بوابة التاجر', textAlign: TextAlign.center, style: TextStyle(color: A2Z.ink3Of(context)))))
              : Column(
                  children: [
                    _navBar(),
                    Expanded(
                      child: IndexedStack(
                        index: _tab,
                        children: [
                          _buildEntryTab(),
                          _buildLogisticsTab(),
                          _buildPricingTab(),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  /// شريط التنقل — ثلاث خطوات منفصلة وكل واحدة تحفظ بذاتها (اتفاق العميل)
  Widget _navBar() {
    final items = [
      (Icons.edit_note_rounded, 'بيانات المنتج', '①'),
      (Icons.inventory_2_outlined, 'الكميات والفئات', '②'),
      (Icons.sell_outlined, 'التسعير', '③'),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _tab = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: _tab == i ? A2Z.primaryOf(context).withValues(alpha: 0.10) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(items[i].$3, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: _tab == i ? A2Z.primaryOf(context) : A2Z.ink3Of(context))),
                          const SizedBox(width: 5),
                          Icon(items[i].$1, size: 17, color: _tab == i ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(items[i].$2, style: TextStyle(fontSize: 11.5, fontWeight: _tab == i ? FontWeight.w900 : FontWeight.w600, color: _tab == i ? A2Z.primaryOf(context) : A2Z.ink3Of(context))),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _info(BuildContext ctx, String title, String sub) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: A2Z.primaryOf(ctx).withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: A2Z.primaryOf(ctx).withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(sub, style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(ctx))),
          ],
        ),
      );

  Widget _field(BuildContext ctx, TextEditingController ctrl, String label, {String? hint, int maxLines = 1, TextInputType? keyboard, String? helper}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: ctrl,
            maxLines: maxLines,
            keyboardType: keyboard,
            decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), isDense: true, helperText: helper),
          ),
        ],
      );

  // ---------- الخطوة ①: نموذج الإدخال ----------
  Widget _buildEntryTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        _info(context, '① أدخل بيانات المنتج واحفظ — ثم أضف المنتج التالي مباشرة', 'الاسم والصورة وسعر التكلفة إجبارية، والوصف اختياري. الكميات والفئات في ② والتسعير في ③ — كل خطوة تُحفظ بذاتها، ولا تحتاج إكمال كل شيء دفعة واحدة.'),
        const SizedBox(height: 12),
        _field(context, _nameCtrl, 'اسم المنتج *', hint: 'مثال: رز بشاور'),
        const SizedBox(height: 10),
        // ---------- الصورة: إجبارية — كاميرا أولاً مع المعرض ----------
        Text('صورة المنتج *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < _images.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(base64Decode(_images[i].split(',').last), width: 64, height: 64, fit: BoxFit.cover, gaplessPlayback: true),
                    ),
                    PositionedDirectional(
                      end: -6,
                      top: -6,
                      child: InkWell(
                        onTap: () => setState(() => _images.removeAt(i)),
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
              InkWell(
                onTap: _imgBusy ? null : _pickImage,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.5), width: 1.5),
                  ),
                  child: _imgBusy
                      ? const SizedBox(width: 20, height: 20, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                      : Icon(Icons.add_a_photo_rounded, size: 24, color: A2Z.primaryOf(context)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        _field(context, _costCtrl, 'سعر التكلفة *', hint: 'مثال: 1200 — تكلفة التحضير أو الشراء', keyboard: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _field(context, _descCtrl, 'الوصف (اختياري)', hint: 'مثال: رز بشاور مع لحم غنم — يكفي 3 أشخاص', maxLines: 2),
        const SizedBox(height: 10),
        _field(context, _serialCtrl, 'الرقم التسلسلي / الباركود (اختياري)', hint: 'اتركه فارغاً ليُولَّد تلقائياً — التكرار يُرفض', keyboard: TextInputType.text),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _saving ? null : _saveBasics,
          icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded, size: 18),
          label: const Text('حفظ المنتج'),
        ),
        const SizedBox(height: 10),
        Text('يُضاف المنتج إلى «الكميات والفئات» ② فور الحفظ — ويظهر للزبون بعد تسعيره في ③', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
        // ---------- المنتجات المضافة في هذه الجلسة (إدخال متتالٍ) ----------
        if (_sessionAdded.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('أُضيف في هذه الجلسة (${_sessionAdded.length}) — واصل الإدخال', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.okOf(context))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final n in _sessionAdded.take(12))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: A2Z.okOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.4)),
                  ),
                  child: Text('✅ $n', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.okOf(context))),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ---------- الخطوة ②: الكميات والفئات ----------
  Widget _buildLogisticsTab() {
    if (_products.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
        children: [
          _info(context, 'لا توجد منتجات بعد', 'أضف منتجاتك من الخطوة ① «بيانات المنتج» أولاً — ثم عد إلى هنا لتحديد وحدة البيع والكمية والفئة لكل منتج.'),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        _info(context, '② لكل منتج: وحدة البيع والكمية والفئة — وحفظ مستقل لكل منتج', 'وحدة البيع: وجبة افتراضياً وقابلة للتغيير لكل منتج (صحن/نفر/حبة) مع خيار نصف الوحدة. الكمية اختيارية: فارغة = متاح دائماً، ورقم = تتبع المخزون وعند نفاده يظهر «غير متوفر» دون حذف المنتج.'),
        const SizedBox(height: 10),
        for (final p in _products)
          _FoodLogisticsCard(
            key: ValueKey('log-${p.id}-${p.unitStep}-${p.stock}-${p.stockType}-${p.categoryId ?? 0}-${p.price}-${p.wholesalePrice}-${p.bulkPrice}'),
            product: p,
            categories: _categories,
            onSave: ({required String unit, required double unitStep, double? qtyUnits, double? minOrderUnits, int? categoryId, required bool resetPrices}) =>
                _saveLogistics(p, unit: unit, unitStep: unitStep, qtyUnits: qtyUnits, minOrderUnits: minOrderUnits, categoryId: categoryId, resetPrices: resetPrices),
            onAddCategory: _addCategory,
          ),
      ],
    );
  }

  // ---------- الخطوة ③: التسعير ----------
  List<Product> get _searchedProducts {
    if (_search.trim().isEmpty) return _products;
    final q = _search.trim().toLowerCase();
    return _products.where((p) => '${p.name} ${p.desc} ${p.barcode}'.toLowerCase().contains(q)).toList();
  }

  Widget _buildPricingTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        _info(context, '③ سعّر كل منتج بوحدة البيع — مستويات البيع كما هي تماماً', 'اضغط على المنتج لفتح التسعير، أو ابحث باسمه أو برقمه التسلسلي. الجملة وجملة الجملة اختيارية، وطلب السعر الخاص بقاعدة القفل الحالية. عند الحفظ يظهر المنتج للزبون.'),
        const SizedBox(height: 10),
        TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _search = v),
          decoration: InputDecoration(
            labelText: 'بحث بالاسم أو الرقم التسلسلي',
            border: const OutlineInputBorder(),
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _search.isEmpty ? null : IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () { _searchCtrl.clear(); setState(() => _search = ''); }),
          ),
        ),
        const SizedBox(height: 10),
        if (_searchedProducts.isEmpty)
          _info(context, _search.isEmpty ? 'لا توجد منتجات بعد' : 'لا نتائج للبحث', _search.isEmpty ? 'أضف منتجاتك من الخطوة ① «بيانات المنتج» أولاً.' : 'جرّب اسماً آخر أو امسح كلمة البحث.')
        else
          for (final p in _searchedProducts)
            _FoodPricingCard(
              key: ValueKey('price-${p.id}-${p.price}-${p.wholesalePrice}-${p.bulkPrice}-${p.isSpecialPrice}-${p.active}'),
              product: p,
              onSave: ({required int retailStepPrice, required int wholesalePrice, required int wholesaleMinSteps, required int bulkPrice, required int bulkMinSteps, required bool special}) =>
                  _savePricing(p, retailStepPrice: retailStepPrice, wholesalePrice: wholesalePrice, wholesaleMinSteps: wholesaleMinSteps, bulkPrice: bulkPrice, bulkMinSteps: bulkMinSteps, special: special),
            ),
      ],
    );
  }
}

// ============================================================
// بطاقة منتج — الخطوة ②: وحدة البيع + الكمية + الفئة (حفظ مستقل)
// ============================================================
class _FoodLogisticsCard extends StatefulWidget {
  final Product product;
  final List<ProductCategory> categories;
  final FoodSaveLogistics onSave;
  final FoodAddCategory onAddCategory;

  const _FoodLogisticsCard({super.key, required this.product, required this.categories, required this.onSave, required this.onAddCategory});

  @override
  State<_FoodLogisticsCard> createState() => _FoodLogisticsCardState();
}

class _FoodLogisticsCardState extends State<_FoodLogisticsCard> {
  late String _unit;
  late bool _half;
  late int? _categoryId;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _minOrderCtrl;
  bool _expanded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _unit = p.unit;
    _half = p.unitStep < 1;
    _categoryId = p.categoryId;
    // الكمية الحالية بوحدة البيع — «عند الطلب» يتركها فارغة (متاح دائماً)
    if (p.stockType != 'ON_DEMAND') {
      final u = p.stepsToUnits(p.stock);
      _qtyCtrl = TextEditingController(text: u == u.roundToDouble() ? u.round().toString() : u.toString());
    } else {
      _qtyCtrl = TextEditingController();
    }
    _minOrderCtrl = TextEditingController(
        text: p.minOrderSteps > 0 ? () { final u = p.stepsToUnits(p.minOrderSteps); return u == u.roundToDouble() ? u.round().toString() : u.toString(); }() : '');
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _minOrderCtrl.dispose();
    super.dispose();
  }

  List<String> get _unitChoices => [...kFoodUnits, if (!kFoodUnits.contains(widget.product.unit)) widget.product.unit];

  ProductCategory? get _category {
    final id = _categoryId;
    if (id == null) return null;
    for (final c in widget.categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> _addCategoryDialog() async {
    final ctrl = TextEditingController();
    final res = await showDialog<(bool, String, int?)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فئة جديدة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'اسم الفئة', hintText: 'مثال: ساندويتشات', border: OutlineInputBorder(), isDense: true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, (false, '', null)), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.length < 2) {
                toast(ctx, 'اسم الفئة قصير جداً — حرفان على الأقل', error: true);
                return;
              }
              final r = await widget.onAddCategory(name);
              if (ctx.mounted) Navigator.pop(ctx, r);
            },
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (!mounted || res == null) return;
    final (ok, msg, id) = res;
    toast(context, msg, error: !ok);
    if (ok && id != null) setState(() => _categoryId = id);
  }

  double? _parseUnits(String text, {required String fieldName}) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final v = double.tryParse(t.replaceAll(',', '.'));
    if (v == null || v <= 0) {
      toast(context, '$fieldName: أدخل رقماً صحيحاً أكبر من صفر', error: true);
      return null;
    }
    return v;
  }

  Future<void> _save() async {
    if (_busy) return;
    final p = widget.product;
    final stepNow = _half ? 0.5 : 1.0;
    final unitChanged = _unit != p.unit || stepNow != p.unitStep;
    final hasPrices = p.price > 0 || p.wholesalePrice > 0 || p.bulkPrice > 0;
    var reset = false;
    // اتفاق العميل: تغيير الوحدة بعد التسعير يصفّر الأسعار مع تنبيه واضح
    if (unitChanged && hasPrices) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تغيير وحدة البيع', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          content: Text(
            'المنتج «${p.name}» مسعّر بالوحدة القديمة (${p.unit}). تغيير الوحدة إلى «$_unit» يصفّر أسعار التجزئة والجملة ويستلزم إعادة إدخالها في «التسعير» ③.\n\nهل تريد المتابعة؟',
            style: const TextStyle(fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة وتصفير الأسعار')),
          ],
        ),
      );
      if (proceed != true) return;
      reset = true;
    }
    final qty = _parseUnits(_qtyCtrl.text, fieldName: 'الكمية');
    if (qty == null && _qtyCtrl.text.trim().isNotEmpty) return;
    final minOrder = _parseUnits(_minOrderCtrl.text, fieldName: 'أقل كمية للطلب');
    if (minOrder == null && _minOrderCtrl.text.trim().isNotEmpty) return;
    if (qty != null && minOrder != null && minOrder > qty) {
      toast(context, 'تنبيه غير معيق: أقل كمية للطلب أكبر من الكمية المتوفرة', warning: true);
    }
    setState(() => _busy = true);
    final (ok, msg) = await widget.onSave(unit: _unit, unitStep: stepNow, qtyUnits: qty, minOrderUnits: minOrder, categoryId: _categoryId, resetPrices: reset);
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, msg, error: !ok);
    if (ok) setState(() => _expanded = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final cat = _category;
    final tracked = p.stockType != 'ON_DEMAND';
    final qtyWarn = () {
      final q = double.tryParse(_qtyCtrl.text.replaceAll(',', '.'));
      final m = double.tryParse(_minOrderCtrl.text.replaceAll(',', '.'));
      return q != null && m != null && m > q;
    }();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _expanded ? A2Z.primaryOf(context).withValues(alpha: 0.5) : A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          // ---------- رأس البطاقة: الاسم + حالة سريعة ----------
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _chip(context, tracked ? 'متوفر: ${p.stepsLabel(p.stock)}' : 'متاح دائماً', tracked ? A2Z.primaryOf(context) : A2Z.okOf(context)),
                            _chip(context, p.price > 0 ? 'مسعّر ✅' : 'بلا سعر بعد', p.price > 0 ? A2Z.okOf(context) : A2Z.warnOf(context)),
                            if (cat != null) _chip(context, '${cat.emoji} ${cat.name}', A2Z.ink3Of(context)),
                            if (p.minOrderText != null) _chip(context, 'أقل طلب ${p.minOrderText}', A2Z.ink3Of(context)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(_expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: A2Z.ink3Of(context)),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 18),
                  Text('وحدة البيع — لكل منتج على حدة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final u in _unitChoices)
                        ChoiceChip(
                          label: Text(u, style: TextStyle(fontSize: 12, fontWeight: _unit == u ? FontWeight.w900 : FontWeight.w600)),
                          selected: _unit == u,
                          onSelected: (_) => setState(() => _unit = u),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _half,
                    onChanged: (v) => setState(() => _half = v),
                    title: const Text('السماح بنصف وحدة (0.5)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    subtitle: Text('الزبون يبدأ من نص الوحدة ويزيد: نص ← 1 ← 1.5', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _qtyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'الكمية المتوفرة (اختياري — بوحدة «$_unit»)',
                      hintText: 'فارغ = متاح دائماً — مثال: 50',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      helperText: 'رقم = يبدأ تتبع المخزون وينقص مع كل طلب، وعند نفاده يظهر «غير متوفر»',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _minOrderCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'أقل كمية يمكن للعميل طلبها (اختياري)',
                      hintText: 'الافتراضي 1 $_unit — مثال: 2',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  if (qtyWarn)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('تنبيه غير معيق: أقل كمية للطلب أكبر من الكمية المتوفرة', style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context))),
                    ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: _category != null || _categoryId == null ? _categoryId : null,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'الفئة (اختياري — أو عام)', border: OutlineInputBorder(), isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('عام (بلا فئة)', style: TextStyle(fontSize: 12.5))),
                      for (final c in widget.categories.where((c) => c.isActive))
                        DropdownMenuItem<int?>(value: c.id, child: Text('${c.emoji} ${c.name}', style: const TextStyle(fontSize: 12.5))),
                      const DropdownMenuItem<int?>(value: -1, child: Text('➕ فئة جديدة…', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900))),
                    ],
                    onChanged: (v) {
                      if (v == -1) {
                        _addCategoryDialog();
                      } else {
                        setState(() => _categoryId = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded, size: 18),
                    label: const Text('حفظ الوحدة والكمية والفئة'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext ctx, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
      );
}

// ============================================================
// بطاقة منتج — الخطوة ③: التسعير بوحدة البيع + مستويات البيع كما هي
// (تجزئة / جملة / جملة الجملة / طلب سعر خاص — بلا أي تغيير في الآلية)
// ============================================================
class _FoodPricingCard extends StatefulWidget {
  final Product product;
  final FoodSavePricing onSave;

  const _FoodPricingCard({super.key, required this.product, required this.onSave});

  @override
  State<_FoodPricingCard> createState() => _FoodPricingCardState();
}

class _FoodPricingCardState extends State<_FoodPricingCard> {
  late final TextEditingController _retailCtrl;
  late final TextEditingController _wsPriceCtrl;
  late final TextEditingController _wsMinCtrl;
  late final TextEditingController _bulkPriceCtrl;
  late final TextEditingController _bulkMinCtrl;
  late bool _special;
  bool _expanded = false;
  bool _busy = false;

  /// سعر الوحدة المعروض من سعر الخطوة المخزن (السعر المخزن سعر الخطوة)
  String _unitPriceText(int stepPrice, double stepUnits) => stepPrice <= 0 ? '' : '${((stepPrice / stepUnits).round()) ~/ 100}';

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final su = p.stepUnits;
    _retailCtrl = TextEditingController(text: _unitPriceText(p.price, su));
    _wsPriceCtrl = TextEditingController(text: p.hasWholesale ? _unitPriceText(p.wholesalePrice, su) : '');
    _wsMinCtrl = TextEditingController(text: p.hasWholesale ? p.minWholesaleUnitsText : '');
    _bulkPriceCtrl = TextEditingController(text: p.hasBulk ? _unitPriceText(p.bulkPrice, su) : '');
    _bulkMinCtrl = TextEditingController(text: p.hasBulk ? p.minBulkUnitsText : '');
    _special = p.hasSpecialPrice;
  }

  @override
  void dispose() {
    for (final c in [_retailCtrl, _wsPriceCtrl, _wsMinCtrl, _bulkPriceCtrl, _bulkMinCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  /// عدد المستويات المفعّلة الآن — نفس قاعدة القفل الحالية (سعرين على الأقل)
  int get _enabledTiers {
    final retail = Money.parse(_retailCtrl.text) > 0 ? 1 : 0;
    final ws = Money.parse(_wsPriceCtrl.text) > 0 ? 1 : 0;
    final bulk = Money.parse(_bulkPriceCtrl.text) > 0 ? 1 : 0;
    return retail + ws + bulk;
  }

  Future<void> _save() async {
    if (_busy) return;
    final p = widget.product;
    final su = p.stepUnits;
    final retailFils = Money.parseCur(_retailCtrl.text);
    if (retailFils <= 0) {
      toast(context, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر', error: true);
      return;
    }
    // التحويل: سعر الوحدة × خطوة الزيادة = سعر الخطوة المخزن (نفس معادلة النظام الحالية)
    final retailStep = (retailFils * su).round();
    var wsFils = 0;
    var wsMinSteps = 0;
    if (_wsPriceCtrl.text.trim().isNotEmpty) {
      wsFils = Money.parseCur(_wsPriceCtrl.text);
      if (wsFils <= 0) {
        toast(context, 'سعر الجملة غير صالح', error: true);
        return;
      }
      final mu = double.tryParse(_wsMinCtrl.text.trim().replaceAll(',', '.'));
      if (mu == null || mu <= 0) {
        toast(context, 'أدخل أقل كمية للجملة — مثال: من 12 ${p.unit} فأكثر', error: true);
        return;
      }
      wsMinSteps = p.unitsToSteps(mu);
      if (wsFils >= retailFils) {
        toast(context, 'تنبيه: سعر الجملة أعلى من أو يساوي سعر التجزئة — تأكد أن هذا مقصود', warning: true);
      }
    }
    var bulkFils = 0;
    var bulkMinSteps = 0;
    if (_bulkPriceCtrl.text.trim().isNotEmpty) {
      bulkFils = Money.parseCur(_bulkPriceCtrl.text);
      if (bulkFils <= 0) {
        toast(context, 'سعر جملة الجملة غير صالح', error: true);
        return;
      }
      final mu = double.tryParse(_bulkMinCtrl.text.trim().replaceAll(',', '.'));
      if (mu == null || mu <= 0) {
        toast(context, 'أدخل أقل كمية لجملة الجملة', error: true);
        return;
      }
      bulkMinSteps = p.unitsToSteps(mu);
    }
    if (bulkFils > 0 && wsFils > 0 && bulkMinSteps < wsMinSteps) {
      toast(context, 'أدنى كمية جملة الجملة يجب أن تكون ≥ أدنى كمية الجملة', error: true);
      return;
    }
    setState(() => _busy = true);
    final (ok, msg) = await widget.onSave(
      retailStepPrice: retailStep,
      wholesalePrice: wsFils > 0 ? (wsFils * su).round() : 0,
      wholesaleMinSteps: wsMinSteps,
      bulkPrice: bulkFils > 0 ? (bulkFils * su).round() : 0,
      bulkMinSteps: bulkMinSteps,
      special: _special && _enabledTiers >= 2,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _expanded = false;
    });
    toast(context, msg, error: !ok);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final su = p.stepUnits;
    // تنبيه غير معيق: البيع أقل من التكلفة (اتفاق العميل — يستطيع المتابعة)
    final retailFils = Money.parseCur(_retailCtrl.text);
    final underCost = p.costPrice > 0 && retailFils > 0 && retailFils < p.costPrice;
    final specialUnlocked = _enabledTiers >= 2;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _expanded ? A2Z.primaryOf(context).withValues(alpha: 0.5) : A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _chip(
                              context,
                              p.price > 0 ? '${_unitPriceText(p.price, su)} لكل ${p.unit}' : 'بلا سعر — غير ظاهر للزبون',
                              p.price > 0 ? A2Z.okOf(context) : A2Z.warnOf(context),
                            ),
                            if (p.hasWholesale) _chip(context, 'جملة: من ${p.minWholesaleUnitsText} ${p.unit}', A2Z.ink3Of(context)),
                            if (p.hasBulk) _chip(context, 'جملة الجملة: من ${p.minBulkUnitsText} ${p.unit}', A2Z.ink3Of(context)),
                            if (p.hasSpecialPrice) _chip(context, 'طلب سعر خاص ✅', A2Z.ink3Of(context)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(_expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: A2Z.ink3Of(context)),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 18),
                  _info(context, 'كل مستوى له سعره وأقل كمية — الزبون لا يختار المستوى، الكمية هي التي تختاره', 'يطلب 1 بسعر التجزئة، ويزيد إلى الحد المحدد فيتحول تلقائياً لسعر الجملة. اترك السعر فارغاً لتعطيل المستوى.'),
                  const SizedBox(height: 10),
                  _levelField(_retailCtrl, 'سعر التجزئة (لكل ${p.unit}) *', 'مثال: 2500', locked: true),
                  if (underCost)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('تنبيه غير معيق: سعر البيع أقل من سعر التكلفة (${p.costPrice ~/ 100})', style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context))),
                    ),
                  const SizedBox(height: 10),
                  _levelField(_wsPriceCtrl, 'سعر الجملة (أرخص من التجزئة)', 'اختياري — اتركه فارغاً لتعطيل المستوى'),
                  const SizedBox(height: 8),
                  _levelField(_wsMinCtrl, 'أقل كمية للجملة — من كم ${p.unit} فأكثر؟', 'مثال: 12', keyboard: TextInputType.number),
                  const SizedBox(height: 10),
                  _levelField(_bulkPriceCtrl, 'سعر جملة الجملة (أرخص سعر)', 'اختياري — اتركه فارغاً لتعطيل المستوى'),
                  const SizedBox(height: 8),
                  _levelField(_bulkMinCtrl, 'أقل كمية لجملة الجملة', 'مثال: 100', keyboard: TextInputType.number),
                  const SizedBox(height: 10),
                  // ---------- طلب سعر خاص — بنفس نص وآلية المعالج الحالي ----------
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: specialUnlocked ? A2Z.okOf(context).withValues(alpha: 0.06) : A2Z.warnOf(context).withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: specialUnlocked ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.warnOf(context).withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(specialUnlocked ? Icons.lock_open_rounded : Icons.lock_rounded, size: 18, color: specialUnlocked ? A2Z.okOf(context) : A2Z.warnOf(context)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('طلب سعر خاص حسب الطلب — للتفاوض مع تجار الجملة الكبار', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                            ),
                            Switch(
                              value: _special && specialUnlocked,
                              onChanged: specialUnlocked ? (v) => setState(() => _special = v) : null,
                            ),
                          ],
                        ),
                        Text(
                          specialUnlocked
                              ? 'مفتوح — فعّلت $_enabledTiers أسعار. الزبون يرى زر «اطلب سعر خاص» ويرسل الكمية والتاجر يرد بسعره'
                              : 'فعّل سعراً ثانياً لتتمكن من تفعيل السعر الخاص — التاجر الذي عنده سعر واحد فقط لا يحتاج تفاوضاً',
                          style: TextStyle(fontSize: 10.5, height: 1.5, color: specialUnlocked ? A2Z.okOf(context) : A2Z.warnOf(context)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded, size: 18),
                    label: const Text('حفظ التسعير'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _info(BuildContext ctx, String title, String sub) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: A2Z.primaryOf(ctx).withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: A2Z.primaryOf(ctx).withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(sub, style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(ctx))),
          ],
        ),
      );

  Widget _levelField(TextEditingController ctrl, String label, String hint, {bool locked = false, TextInputType? keyboard}) => TextField(
        controller: ctrl,
        readOnly: locked,
        keyboardType: keyboard ?? const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), isDense: true, suffixIcon: locked ? const Icon(Icons.lock_outline, size: 16) : null),
      );

  Widget _chip(BuildContext ctx, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
      );
}
