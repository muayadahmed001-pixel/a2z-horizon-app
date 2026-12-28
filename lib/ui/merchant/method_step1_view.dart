// ============================================================
// A2Z HORIZON — الشاشة (١) إدخال المنتج (v16.32)
// مطابقة لملف HTML المرجعي المعتمد A2Z App:
//  • لا رموز ولا شبكة رموز — «تجهيز المنتج تلقائياً»: يختار النظام
//    طريقة البيع المناسبة من اسم المنتج وقسمه (6 طرق بيع).
//  • بيانات المنتج الأساسية: صورة (حتى 6 صور) + اسم + قسم + قسم مخصص
//    + وصف مختصر، ثم تفاصيل الطريقة (وجبات/إضافات، وزن/وحدات/تجهيز،
//    مقاسات/ألوان، وحدات متعددة) ثم الباركود ثم الحفظ.
//  • قائمة الأصناف المدخلة مع تعديل وحذف.
// التصميم بهوية A2Z (Theme / A2Z tokens) وسير العمل مطابق للمرجع.
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/sale_methods.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';
import 'entry_menu.dart';
import 'method_flow_shared.dart';
import 'method_step3_view.dart';
import 'step123_shared.dart';

class MethodStep1View extends StatefulWidget {
  final int? initialStoreId;
  const MethodStep1View({super.key, this.initialStoreId});

  @override
  State<MethodStep1View> createState() => _MethodStep1ViewState();
}

class _MethodStep1ViewState extends State<MethodStep1View> {
  int? _storeId;
  List<Product> _products = [];
  bool _loading = true;
  Object? _error; // دورة 22: فشل التحميل يظهر بطاقة إعادة محاولة بدل سبينر أبد
  bool _saving = false;
  bool _imgBusy = false;

  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  // دورة 25 (ملاحظة العميل): الحجم الحالي — كبير/صغير/وسط أو أي حجم يكتبه
  // التاجر للمنتج العام؛ يُحفظ مع اسم المنتج (sizeName) ويظهر للزبون.
  String _sizeName = '';
  final List<String> _images = [];
  final Set<String> _customCategories = {};
  String _category = kSaleMethods.last.sections.first;
  ProductMethodInfo _info = ProductMethodInfo.blank(kSaleMethods.last);
  int? _editingId;
  String _editingName = '';
  bool _manualMethodLocked = false;
  // v3 المرجعي: مرحلتا قائمة الإدخال — ٠ = مجموعة النشاط، ١ = الرمز،
  // ٢ = رمز مختار فتظهر حقول المنتج.
  int _entryStage = 0;
  String? _groupId;
  String? _symbolId;

  @override
  void initState() {
    super.initState();
    _nameCtrl.addListener(_onNameChanged);
    _bootstrap();
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onNameChanged);
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _barcodeCtrl.dispose();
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
    if (sid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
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

  bool _validCategoryFor(SaleMethod m, String c) =>
      m.sections.contains(c) || _customCategories.contains(c);

  /// أقسام الطريقة الحالية + الأقسام المخصصة + أقسام منتجات المتجر (كما getAllCategories)
  List<String> _categoriesFor(SaleMethod m) {
    final out = <String>[...m.sections, ..._customCategories];
    for (final p in _products) {
      final c = p.category.trim();
      if (c.isNotEmpty &&
          !out.contains(c) &&
          !kSaleMethods.any((x) => x.sections.contains(c))) {
          out.add(c);
          }
    }
    return out;
  }

  /// تبديل طريقة البيع تلقائياً مع الحفاظ على بيانات المنتج (كالمرجع switchStep1Method)
  void _switchMethod(SaleMethod m, {String preferredCategory = ''}) {
    final next = ProductMethodInfo.blank(m, name: _nameCtrl.text);
    final cats = _categoriesFor(m);
    _info = next;
    if (preferredCategory.isNotEmpty &&
        _validCategoryFor(m, preferredCategory)) {
      _category = preferredCategory;
    } else if (_validCategoryFor(m, _category)) {
      // أبقِ القسم الحالي إن كان صالحاً للطريقة الجديدة
    } else {
      _category = cats.isNotEmpty
          ? cats.first
          : (m.sections.isNotEmpty ? m.sections.first : _category);
    }
  }

  void _onNameChanged() {
    if (_manualMethodLocked) {
      setState(() {});
      return;
    }
    final detected = inferSaleMethod(_nameCtrl.text, _category);
    if (detected.id != _info.method.id) {
      setState(() => _switchMethod(detected));
    } else {
      setState(() {}); // تحديث سطر «إعداد البيع المقترح»
    }
  }

  void _onCategoryChanged(String value) {
    if (_manualMethodLocked) {
      setState(() => _category = value);
      return;
    }
    final detected = inferSaleMethod('', value);
    setState(() {
      if (detected.id != _info.method.id) {
        _switchMethod(detected, preferredCategory: value);
      } else {
        _category = value;
      }
    });
  }

  Future<void> _addCustomCategory() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'إضافة قسم جديد',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: methodInputDecoration(
            ctx,
            hint: 'اكتب اسم القسم الجديد...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    setState(() {
      _customCategories.add(name);
      _category = name; // كالمرجع: القسم المخصص لا يبدّل الطريقة
    });
    toast(context, 'تم إضافة القسم: $name');
  }

  Future<void> _pickImage() async {
    if (_imgBusy) return;
    if (_images.length >= 6) {
      toast(context, 'وصلت إلى الحد الأقصى: 6 صور', warning: true);
      return;
    }
    setState(() => _imgBusy = true);
    try {
      final f = await A2ZImagePick.pick(
        context,
        maxWidth: 900,
        imageQuality: 68,
      );
      if (f == null) {
        if (mounted) setState(() => _imgBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 12 * 1024 * 1024) {
        if (mounted) {
          setState(() => _imgBusy = false);
          toast(context, 'حجم إحدى الصور أكبر من 12 ميجابايت', error: true);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _images.add('data:image/jpeg;base64,${base64Encode(bytes)}');
        _imgBusy = false;
      });
      toast(context, 'تمت إضافة الصور بنجاح');
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  List<({Map<String, String> options, String label, String image})>
  _buildVariantSpecs() {
    if (!_info.method.isVariants) return const [];
    final a1 = _info.axis1.where((e) => e.trim().isNotEmpty).toList();
    final a2 = _info.axis2.where((e) => e.trim().isNotEmpty).toList();
    return [
      for (final v1 in a1)
        for (final v2 in a2)
          (
            options: {_info.axis1Name: v1, _info.axis2Name: v2},
            label: '$v1 • $v2',
            image: '',
          ),
    ];
  }

  String _variantsText() {
    if (!_info.method.isVariants) return '';
    final parts = <String>[];
    if (_info.axis1.isNotEmpty) {
        parts.add('${_info.axis1Name}: ${_info.axis1.join(', ')}');
    }
    if (_info.axis2.isNotEmpty) {
        parts.add('${_info.axis2Name}: ${_info.axis2.join(', ')}');
    }
    return parts.join(' | ');
  }

  void _resetForm() {
    _nameCtrl.clear();
    _descCtrl.clear();
    _barcodeCtrl.clear();
    _images.clear();
    _editingId = null;
    _editingName = '';
    _sizeName = '';
    _manualMethodLocked = false;
    _entryStage = 0;
    _groupId = null;
    _symbolId = null;
    final m = _info.method;
    _info = ProductMethodInfo.blank(m);
    final cats = _categoriesFor(m);
    _category = cats.isNotEmpty ? cats.first : m.sections.first;
  }

  /// v3: اختيار مجموعة نشاط — يبدّل طريقة المحرك ويجهّز القسم الأول
  void _onGroupSelected(EntryGroup g) {
    setState(() {
      _groupId = g.id;
      _symbolId = null;
      _entryStage = 1;
      _manualMethodLocked = true;
      if (_info.method.id != g.engineMethodId) {
        _switchMethod(
          saleMethodById(g.engineMethodId),
          preferredCategory: g.symbols.first.defaultCategory,
        );
      } else if (_validCategoryFor(_info.method, g.symbols.first.defaultCategory)) {
        _category = g.symbols.first.defaultCategory;
      }
    });
  }

  /// v3: اختيار رمز منتج — يطبّق القسم والوحدات/القوالب الافتراضية
  void _onSymbolSelected(EntrySymbol s) {
    setState(() {
      _symbolId = s.id;
      _entryStage = 2;
      _manualMethodLocked = true;
      applyEntrySymbol(_info, s);
      if (_validCategoryFor(_info.method, s.defaultCategory)) {
        _category = s.defaultCategory;
      } else {
        _customCategories.add(s.defaultCategory);
        _category = s.defaultCategory;
      }
    });
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null || _saving) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      toast(context, 'يرجى كتابة اسم الصنف', error: true);
      return;
    }
    // الاسم والقسم يقترحان طريقة تلقائياً ما لم يختر التاجر بطاقة صريحة.
    if (!_manualMethodLocked) {
      final detected = inferSaleMethod(name, _category);
      if (detected.id != _info.method.id) {
        setState(() {
          final keepCat = _category;
          _switchMethod(detected, preferredCategory: keepCat);
        });
      }
    }
    if (_info.method.isVariants &&
        (_info.axis1.isEmpty || _info.axis2.isEmpty)) {
      toast(
        context,
        'اختر مقاساً أو موديلًا واحداً على الأقل ولوناً واحداً على الأقل',
        error: true,
      );
      return;
    }
    // v3: الوجبة تُحفظ مسعّرة فوراً — كل وحدة مفعّلة تحتاج سعراً وخصم مخزون
    if (_info.method.isFood) {
      final rows = _info.mealOptions.where((o) => o.enabled).toList();
      if (rows.isEmpty ||
          rows.any((o) => o.price <= 0 || o.stockFactor <= 0)) {
        toast(context, 'فعّل وحدة بيع وأدخل سعرها وكمية الخصم', error: true);
        return;
      }
    }
    setState(() => _saving = true);

    if (_editingId != null) {
      final r = await app.repo.updateMethodProductBasics(
        ownerId: app.me!.id,
        productId: _editingId!,
        name: name,
        desc: _descCtrl.text,
        category: _category,
        barcode: _barcodeCtrl.text,
        unit: _info.method.defaultUnit,
        methodMeta: _info.toJson(),
        sizeName: _sizeName,
        variantsText: _info.method.isVariants ? _variantsText() : null,
        variantSpecs: _buildVariantSpecs(),
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (r.ok) _resetForm();
      });
      toast(context, r.message, error: !r.ok);
      if (r.ok) await _reload();
      return;
    }

    final attrs = <String, String>{ProductMethodInfo.attrKey: _info.encode()};
    final r = await app.repo.createSymbolProductBasics(
      ownerId: app.me!.id,
      storeId: sid,
      symbolName: _category,
      symbolEmoji: '', // بلا رموز/إيموجي — منتجات المسار الجديد لا تحمل رمزاً
      defaultUnit: _info.method.defaultUnit,
      name: name,
      images: List<String>.from(_images),
      desc: _descCtrl.text,
      barcode: _barcodeCtrl.text.trim(),
      attributes: attrs,
      prepOptions: List<String>.from(_info.prepOptions),
      sizeName: _sizeName,
      variantSpecs: _buildVariantSpecs(),
      variantsText: _variantsText(),
      stockType: _info.method.isFood ? 'PREPARED' : 'STOCK',
    );
    // كالمرجع: الكمية الافتراضية 10 للمنتجات العادية (التشكيلات تبدأ صفراً)
    if (r.ok && r.entityId != null && !_info.method.isVariants) {
      await app.repo.setSymbolProductQty(
        ownerId: app.me!.id,
        productId: r.entityId!,
        qtyUnits: 10,
      );
    }
    // v3: الوجبة تُسعّر فور حفظها — أقل سعر للوحدات المفعّلة سعر تجزئة
    if (r.ok && r.entityId != null && _info.method.isFood) {
      final prices = _info.mealOptions
          .where((o) => o.enabled && o.price > 0)
          .map((o) => o.price)
          .toList();
      if (prices.isNotEmpty) {
        await app.repo.saveMethodPricing(
          ownerId: app.me!.id,
          productId: r.entityId!,
          retailPrice: prices.reduce((a, b) => a < b ? a : b),
          unit: _info.method.defaultUnit,
          methodMeta: _info.toJson(),
          activate: true,
        );
      }
    }
    final savedFood = _info.method.isFood;
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok) _resetForm();
    });
    toast(
      context,
      r.ok
          ? (savedFood
                ? 'تم حفظ الوجبة وأسعارها'
                : 'تم حفظ الصنف! حدد سعره الآن في الخطوة (٣)')
          : r.message,
      error: !r.ok,
    );
    if (r.ok) {
      await _reload();
      // v3: بعد حفظ صنف غير مسعّر ينتقل التاجر مباشرة إلى التسعير (٣)
      if (!mounted || savedFood) return;
      if (!context.mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MethodStep3View(initialStoreId: sid),
        ),
      );
    }
  }

  Future<void> _startEdit(Product p) async {
    final info = ProductMethodInfo.fromProduct(p);
    // حمّل بيانات المنتج في النموذج (كما data-edit-prod في HTML)
    final imgs = p.images.isNotEmpty
        ? List<String>.from(p.images)
        : (p.displayImage.trim().isNotEmpty
              ? <String>[p.displayImage]
              : <String>[]);
    setState(() {
      _editingId = p.id;
      _editingName = p.name;
      _nameCtrl.text = p.name;
      _descCtrl.text = p.desc;
      _barcodeCtrl.text = p.barcode;
      _sizeName = p.sizeName.trim();
      _images
        ..clear()
        ..addAll(
          imgs.where((e) => e.startsWith('data:') || e.startsWith('http')),
        );
      _info = info;
      _manualMethodLocked = true;
      // v3: استعادة مرحلتي قائمة الإدخال — الرمز والمجموعة من بيانات الطريقة
      var symId = info.symbolId.isNotEmpty ? info.symbolId : '';
      if (entrySymbolById(symId) == null) symId = '';
      var gid = info.groupId.isNotEmpty ? info.groupId : '';
      if (entryGroupById(gid) == null) {
        gid = entryGroupForMethod(info.method.id)?.id ?? '';
      }
      _entryStage = 2;
      _symbolId = symId.isEmpty ? null : symId;
      _groupId = gid.isEmpty ? null : gid;
      _category = p.category.trim().isEmpty
          ? info.method.sections.first
          : p.category.trim();
      if (!_categoryExistsInMethod(info.method, _category)) {
          _customCategories.add(_category);
      }
    });
    toast(context, 'وضع التعديل: ${p.name}');
  }

  bool _categoryExistsInMethod(SaleMethod m, String c) =>
      m.sections.contains(c) || _customCategories.contains(c);

  void _cancelEdit() {
    setState(() {
      _resetForm();
      _info = ProductMethodInfo.blank(kSaleMethods.last);
      _category = _categoriesFor(_info.method).first;
    });
  }

  Future<void> _delete(Product p) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف «${p.name}»؟',
      message:
          'سيُحذف المنتج نهائياً مع تشكيلاته ومخزونه. سجلات الطلبات السابقة تحتفظ باسمه وسعره لحظة البيع.',
      confirmLabel: 'حذف نهائي',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.repo.deleteProduct(
      ownerId: app.me!.id,
      productId: p.id,
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '١. إدخال المنتج',
          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
        ),
        // v16.40 (بلاغ العميل): حُذف شريح «٢. الكميات» من الزاوية اليسرى — التنقل
        // بين الخطوات يتم من بوابة التاجر فقط، والشاشة تحتفظ بمسار إدخال واحد نظيف.
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          // دورة 22: فشل تحميل قائمة المنتجات للإدخال — بطاقة إعادة المحاولة المعتمدة
          ? ErrorRetryCard(
              label: 'تعذر تحميل قائمة منتجات المتجر',
              error: '$_error',
              onRetry: _reload,
            )
          : _storeId == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'لا يوجد متجر تاجر محدد — افتح الشاشة من بوابة التاجر',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: A2Z.ink3Of(context)),
                ),
              ),
            )
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    final m = _info.method;
    final categories = _categoriesFor(m);
    if (!categories.contains(_category)) categories.insert(0, _category);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        if (_editingId != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: A2Z.commerceSoftOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: A2Z.commerceBorderOf(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'تعديل: $_editingName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: A2Z.commerceDeepOf(context),
                    ),
                  ),
                ),
                InkWell(
                  onTap: _cancelEdit,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'إلغاء',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: A2Z.commerceOf(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // ============ v3: قائمة إدخال الأنشطة والرموز ============
        FlowCard(
          padding: const EdgeInsets.all(13),
          child: EntryMenu(
            selectedGroup: entryGroupById(_groupId),
            selectedSymbol: entrySymbolById(_symbolId),
            onGroupSelected: _onGroupSelected,
            onSymbolSelected: _onSymbolSelected,
          ),
        ),
        const SizedBox(height: 12),

        // v3 المرجعي: حقول المنتج تظهر بعد اختيار رمز النشاط
        if (_entryStage == 2) ...[
        // ============ أولاً: بيانات المنتج الأساسية ============
        FlowCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'أولاً: بيانات المنتج الأساسية',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: A2Z.inkOf(context),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _imageAddBox(context),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      children: [
                        TextField(
                          controller: _nameCtrl,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: A2Z.inkOf(context),
                          ),
                          decoration: methodInputDecoration(
                            context,
                            hint:
                                'اكتب اسم المنتج (مثال: لحم، سجاد، قميص، بروست...)',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey(
                                  'cat_${m.id}_${categories.length}_$_category',
                                ),
                                initialValue: categories.contains(_category)
                                    ? _category
                                    : categories.first,
                                isExpanded: true,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: A2Z.inkOf(context),
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                  filled: true,
                                  fillColor: A2Z.softBgOf(context),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: A2Z.lineOf(context),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: A2Z.primary,
                                      width: 1.6,
                                    ),
                                  ),
                                ),
                                items: [
                                  for (final c in categories)
                                    DropdownMenuItem(
                                      value: c,
                                      child: Text(
                                        c,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) _onCategoryChanged(v);
                                },
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _addCustomCategory,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: A2Z.softBgOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: A2Z.lineOf(context),
                                  ),
                                ),
                                child: Text(
                                  '+ قسم',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: A2Z.commerceOf(context),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 60,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _images.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => _imageThumb(i),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'يمكن إضافة حتى 6 صور للمنتج. الصورة الأولى هي الصورة الرئيسية.',
                style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                style: TextStyle(fontSize: 12.5, color: A2Z.inkOf(context)),
                decoration: methodInputDecoration(
                  context,
                  hint: 'وصف مختصر يظهر للعميل (اختياري)',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ============ ثانياً: تفاصيل المنتج ============
        FlowCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'ثانياً: تفاصيل المنتج',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: A2Z.inkOf(context),
                ),
              ),
              const SizedBox(height: 12),
              if (m.isFood) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: A2Z.okSoftOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: A2Z.okOf(context).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'وضع المطاعم الجاهزة (بدون كيلو نهائياً) — مثلاً: ربع / نص / نفر / وجبة مع الإضافات. لبيع الأسماك بالكيلو بدّل إلى طريقة «بالكيلو أو بالسعر».',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                      color: A2Z.okOf(context),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              MethodSetupFields(
                key: ValueKey('setup_${m.id}'),
                info: _info,
                currentSizeName: _sizeName,
                onSizeName: (v) => setState(() => _sizeName = v),
                fixedSingleOption: _symbolId == 'sym_food',
                onChanged: () {},
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _barcodeCtrl,
                style: TextStyle(fontSize: 12.5, color: A2Z.inkOf(context)),
                decoration: methodInputDecoration(
                  context,
                  hint: 'رمز الصنف / الباركود (مثال: 18-1)',
                  suffixIcon: IconButton(
                    tooltip: 'مسح الباركود',
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                    onPressed: () async {
                      final code = await scanBarcode123(context);
                      if (!mounted || code == null || code.isEmpty) return;
                      _barcodeCtrl.text = code;
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ============ زر الحفظ ============
        SizedBox(
          height: 50,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: A2Z.commerceGradientOf(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _saving ? null : _save,
                child: Center(
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _editingId != null
                              ? 'حفظ تعديلات الصنف'
                              : 'حفظ الصنف والانتقال لإدارة الكمية والتسعير',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        ] else ...[
          // v3: إرشاد قبل اختيار الرمز — الحقول مخفية حتى اكتمال الاختيار
          FlowCard(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                Icon(
                  Icons.touch_app_rounded,
                  size: 18,
                  color: A2Z.okOf(context),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'اختر نشاط متجرك ثم رمز المنتج أعلاه — تظهر حقول الإدخال فوراً وتُجهَّز طريقة البيع والوحدات والقسم تلقائياً.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.55,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],

        // ============ الأصناف المدخلة ============
        FlowCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Text(
                      'الأصناف المدخلة (${_products.length})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'المتجر',
                      style: TextStyle(
                        fontSize: 11,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (_products.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    'لم تُدخل أصنافاً بعد',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                )
              else
                for (var i = 0; i < _products.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: A2Z.lineOf(context)),
                  _productRow(_products[i]),
                ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _imageAddBox(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: _pickImage,
      child: Container(
        width: 84,
        height: 84,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: _imgBusy
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.photo_camera_outlined,
                    size: 22,
                    color: A2Z.ink3Of(context),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'إضافة صورة',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _imageThumb(int i) {
    final img = _images[i];
    Widget child;
    if (img.startsWith('data:')) {
      try {
        child = Image.memory(
          base64Decode(img.split(',').last),
          fit: BoxFit.cover,
          width: 56,
          height: 56,
          gaplessPlayback: true,
        );
      } catch (_) {
        child = const Icon(Icons.broken_image_rounded, size: 20);
      }
    } else if (img.startsWith('http')) {
      child = Image.network(
        img,
        fit: BoxFit.cover,
        width: 56,
        height: 56,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image_rounded, size: 20),
      );
    } else {
      child = const Icon(Icons.image_rounded, size: 20);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 56,
          height: 56,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: child,
        ),
        if (i == 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 1),
              decoration: const BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(11),
                ),
              ),
              alignment: Alignment.center,
              child: const Text(
                'رئيسية',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        Positioned(
          top: -5,
          left: -5,
          child: InkWell(
            onTap: () => setState(() => _images.removeAt(i)),
            child: Container(
              width: 19,
              height: 19,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: A2Z.destructiveOf(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.black
                      : Colors.white,
                  width: 1.2,
                ),
              ),
              child: Icon(
                Icons.close_rounded,
                size: 12,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.black
                    : Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _productRow(Product p) {
    final info = ProductMethodInfo.fromProduct(p);
    final active = p.active == 1 && p.price > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          MethodThumb(product: p, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${p.category.isEmpty ? 'بدون قسم' : p.category} • ${info.method.shortName}${active ? ' • ${p.stepsLabel(p.stock)}' : ' • بانتظار التسعير'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تعديل الصنف',
            icon: Icon(
              Icons.edit_outlined,
              size: 19,
              color: A2Z.inkSoftOf(context),
            ),
            onPressed: () => _startEdit(p),
          ),
          IconButton(
            tooltip: 'حذف الصنف',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: A2Z.ink3Of(context),
            ),
            onPressed: () => _delete(p),
          ),
        ],
      ),
    );
  }
}
