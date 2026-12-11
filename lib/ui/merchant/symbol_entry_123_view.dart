// ============================================================
// A2Z HORIZON — نظام ١-٢-٣ لإدارة المنتجات (v16.17)
// التطبيق الكامل لملف العميل المرجعي «A2Z - نظام إدخال المنتجات
// والكميات والتسعير (١-٢-٣)» على بنية النظام الحقيقية:
// ① إدخال المنتج — شبكة الرموز الـ 12 + لافتة ذكية + النموذج
//    (الاسم إجباري، الصورة برمز جاهز احتياطاً، التكلفة والوصف والباركود
//    اختيارية، المقاسات والألوان تلقائية لرموز الموضة)، وزر
//    «حفظ المنتج وإضافة التالي» مع قائمة المنتجات المضافة.
// ② الكميات — بحث باسم/باركود + فلاتر (الكل/بدون كمية/متوفر) + متدرج
//    (− / الرقم / +) ي حفظ فوري مع كل تغيير.
// ③ التسعير والبيع — بحث + فلاتر (الكل/غير مسعّر/مسعّر) + بطاقات قابلة
//    للفتح: وحدة البيع من وحدات الرمز + التجزئة والجملة وجملة الجملة
//    وطلب السعر الخاص بقاعدة القفل الحالية، والحفظ يُفعّل البيع.
// كل خطوة تحفظ بذاتها — والحفظ عبر الثلاثي العام في repos.dart.
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/product_symbols.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';

/// ألوان الخطوات الثلاث — من الملف المرجعي حرفياً
const Color k123Blue = Color(0xFF1565C0);
const Color k123Emerald = Color(0xFF059669);
const Color k123Amber = Color(0xFFF59E0B);

class SymbolEntry123View extends StatefulWidget {
  final int? initialStoreId;
  final int initialTab; // 0 إدخال / 1 كميات / 2 تسعير
  const SymbolEntry123View({super.key, this.initialStoreId, this.initialTab = 0});

  @override
  State<SymbolEntry123View> createState() => _SymbolEntry123ViewState();
}

class _SymbolEntry123ViewState extends State<SymbolEntry123View> {
  int _tab = 0;
  int? _storeId;
  List<Product> _products = [];
  bool _loading = true;
  final List<String> _sessionAdded = [];

  // ---------- نموذج الخطوة ① ----------
  String _symbolId = 'meals';
  final _nameCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final List<String> _images = [];
  bool _imgBusy = false;
  bool _saving = false;
  final List<String> _sizes = [];
  final List<String> _colors = [];

  // ---------- بحث وفلاتر الخطوتين ② ③ ----------
  final _search2Ctrl = TextEditingController();
  final _search3Ctrl = TextEditingController();
  String _search2 = '';
  String _filter2 = 'all'; // all | zero | instock
  String _search3 = '';
  String _filter3 = 'all'; // all | unpriced | priced

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2);
    _bootstrap();
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _costCtrl, _descCtrl, _serialCtrl, _search2Ctrl, _search3Ctrl]) {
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

  // ============================================================
  // الخطوة ① — حفظ بيانات المنتج
  // ============================================================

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
          _imgBusy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  Future<void> _saveBasics() async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return;
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      toast(context, 'اسم المنتج مطلوب — حرفان على الأقل', error: true);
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
        _sessionAdded.insert(0, name);
        _nameCtrl.clear();
        _costCtrl.clear();
        _descCtrl.clear();
        _serialCtrl.clear();
        _images.clear();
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

  // ============================================================
  // الخطوة ② — تحديث الكمية فوراً
  // ============================================================

  Future<void> _setQty(Product p, num qtyUnits, {bool silent = true}) async {
    final app = context.read<AppState>();
    final r = await app.repo.setSymbolProductQty(ownerId: app.me!.id, productId: p.id, qtyUnits: qtyUnits);
    if (!mounted) return;
    if (!silent || !r.ok) toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  // ============================================================
  // الخطوة ③ — حفظ التسعير وتفعيل البيع
  // ============================================================

  Future<void> _savePricing(
    Product p, {
    required String unit,
    required String retailText,
    required String wholesaleText,
    required String bulkText,
    required bool special,
  }) async {
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return;
    final retail = Money.parseCur(retailText);
    if (retail <= 0) {
      toast(context, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر', error: true);
      return;
    }
    var wholesale = 0;
    if (wholesaleText.trim().isNotEmpty) {
      wholesale = Money.parseCur(wholesaleText);
      if (wholesale <= 0) {
        toast(context, 'سعر الجملة: أدخل رقماً صحيحاً أو اتركه فارغاً', error: true);
        return;
      }
    }
    var bulk = 0;
    if (bulkText.trim().isNotEmpty) {
      bulk = Money.parseCur(bulkText);
      if (bulk <= 0) {
        toast(context, 'سعر جملة الجملة: أدخل رقماً صحيحاً أو اتركه فارغاً', error: true);
        return;
      }
    }
    final r = await app.repo.saveSymbolProductPricing(
      ownerId: app.me!.id,
      storeId: sid,
      productId: p.id,
      unit: unit,
      retailPrice: retail,
      wholesalePrice: wholesale,
      wholesaleMinQty: p.wholesaleMinQty,
      bulkPrice: bulk,
      bulkMinQty: p.bulkMinQty,
      isSpecialPrice: special,
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  // ============================================================
  // الواجهة
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة المنتجات (١ - ٢ - ٣)')),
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
              : Column(
                  children: [
                    _stepHeader(),
                    _navBar(),
                    Expanded(
                      child: IndexedStack(
                        index: _tab,
                        children: [
                          _buildEntryTab(),
                          _buildQtyTab(),
                          _buildPricingTab(),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  static const _stepColors = [k123Blue, k123Emerald, k123Amber];
  static const _stepBadges = ['١', '٢', '٣'];
  static const _stepTitles = ['إدخال المنتج', 'الكميات', 'التسعير والبيع'];

  /// رأس الخطوة — مثل الملف المرجعي: رجوع + شارة ملونة + العنوان + زر الخطوة التالية
  Widget _stepHeader() {
    final c = _stepColors[_tab];
    return Container(
      color: A2Z.surfaceOf(context),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          // زر الرجوع إلى الخطوة السابقة (١ ← الرئيسية عبر AppBar، ٢ ← ١، ٣ ← ٢)
          if (_tab > 0)
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _tab = _tab - 1),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: A2Z.softBgOf(context), shape: BoxShape.circle),
                child: const Icon(Icons.arrow_forward_rounded, size: 20),
              ),
            )
          else
            const SizedBox(width: 36),
          const Spacer(),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(_stepBadges[_tab], style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 8),
          Text(_stepTitles[_tab], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const Spacer(),
          if (_tab < 2)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _tab = _tab + 1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _stepColors[_tab + 1].withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${_stepBadges[_tab + 1]}. ${_stepTitles[_tab + 1]}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _stepColors[_tab + 1])),
                    const SizedBox(width: 2),
                    Icon(Icons.arrow_back_rounded, size: 14, color: _stepColors[_tab + 1]),
                  ],
                ),
              ),
            )
          else
            const SizedBox(width: 36),
        ],
      ),
    );
  }

  /// شريط التنقل الثلاثي — النشط بلون خطوته كما في الملف المرجعي
  Widget _navBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _tab = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == i ? _stepColors[i].withValues(alpha: 0.12) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_stepBadges[i], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: _tab == i ? _stepColors[i] : A2Z.ink3Of(context))),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _stepTitles[i],
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: _tab == i ? FontWeight.w900 : FontWeight.w600, color: _tab == i ? _stepColors[i] : A2Z.ink3Of(context)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoBanner(String title, String sub, Color color) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(sub, style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context))),
          ],
        ),
      );

  /// صورة مصغرة للمنتج: الصورة الملتقطة إن وجدت وإلا رمز المنتج
  Widget _thumb(Product p, {double size = 48}) {
    final img = p.displayImage;
    final isReal = img.startsWith('data:') || img.startsWith('http');
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
        color: A2Z.softBgOf(context),
      ),
      child: isReal
          ? (img.startsWith('http')
              ? Image.network(img, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(p.emoji, style: TextStyle(fontSize: size * 0.5))))
              : Image.memory(base64Decode(img.split(',').last), width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true))
          : Center(child: Text(p.emoji, style: TextStyle(fontSize: size * 0.5))),
    );
  }

  // ============================================================
  // ① إدخال المنتج
  // ============================================================

  Widget _buildEntryTab() {
    final sym = _symbol;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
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
        // ---------- اللافتة الذكية ----------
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
                          : 'وحدة القياس الافتراضية لهذا الرمز: ${sym.defaultUnit} (تُعدل في التسعير).',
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
        Text('صورة المنتج — اختيارية، وتُستكمل برمز الرمز', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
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
                      child: Image.memory(base64Decode(_images[i].split(',').last), width: 60, height: 60, fit: BoxFit.cover, gaplessPlayback: true),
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
            // «أيقونة جاهزة» من الملف المرجعي — استخدام رمز الرمز كصورة
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _images.clear()),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(sym.emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Flexible(child: Text('استخدام أيقونة الرمز جاهزة', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context)))),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        // ---------- بطاقة المقاسات والألوان (رموز الموضة) ----------
        if (sym.hasVariants) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: A2Z.lineOf(context)),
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
            labelText: 'الرقم التسلسلي / الباركود (اختياري)',
            hintText: 'اتركه فارغاً ليُولَّد تلقائياً — التكرار يُرفض',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              tooltip: 'توليد رقم تسلسلي',
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              onPressed: () {
                final code = (1000000 + DateTime.now().millisecondsSinceEpoch % 9000000).toString();
                _serialCtrl.text = code;
                toast(context, 'تم توليد الرقم التسلسلي: $code');
              },
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: k123Blue),
          onPressed: _saving ? null : _saveBasics,
          icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded, size: 18),
          label: const Text('حفظ المنتج وإضافة التالي'),
        ),
        const SizedBox(height: 4),
        Text('يُضاف المنتج إلى (٢) الكميات فور الحفظ — ويظهر للزبون بعد تسعيره في (٣)', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
        // ---------- المنتجات المضافة ----------
        const SizedBox(height: 16),
        Text('المنتجات المضافة (${_products.length})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkSoftOf(context))),
        const SizedBox(height: 8),
        if (_products.isEmpty)
          _infoBanner('لا توجد منتجات بعد', 'أضف أول منتج بالنموذج أعلاه — واصل الإدخال المتتالٍ دون الخروج من الشاشة.', k123Blue)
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
                  _thumb(p),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 3),
                        Text(
                          '${symbol123ForProduct(p.emoji).emoji} ${p.category.isNotEmpty ? p.category : symbol123ForProduct(p.emoji).name}${p.barcode.isNotEmpty ? ' • #${p.barcode}' : ''}',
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

  // ============================================================
  // ② الكميات
  // ============================================================

  List<Product> get _qtyFiltered {
    Iterable<Product> list = _products;
    final q = _search2.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((p) => '${p.name} ${p.barcode}'.toLowerCase().contains(q));
    }
    if (_filter2 == 'zero') list = list.where((p) => p.tracksQuantity && p.stock <= 0);
    if (_filter2 == 'instock') list = list.where((p) => p.tracksQuantity && p.stock > 0);
    return list.toList();
  }

  Widget _buildQtyTab() {
    final zeroCount = _products.where((p) => p.tracksQuantity && p.stock <= 0).length;
    final inCount = _products.where((p) => p.tracksQuantity && p.stock > 0).length;
    final list = _qtyFiltered;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        _infoBanner('٢ حدّد الكمية المتوفرة لكل منتج — وتُحفظ فوراً مع كل تغيير', 'ابحث باسم المنتج أو رقمه التسلسلي، أو استخدم الفلاتر. الكمية بصفر تعني «بدون كمية» ولا يُحذف المنتج.', k123Emerald),
        const SizedBox(height: 10),
        TextField(
          controller: _search2Ctrl,
          onChanged: (v) => setState(() => _search2 = v),
          decoration: InputDecoration(
            labelText: 'ابحث باسم المنتج أو اكتب الباركود…',
            border: const OutlineInputBorder(),
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _search2.isEmpty ? null : IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () { _search2Ctrl.clear(); setState(() => _search2 = ''); }),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (id, label) in [('all', 'الكل (${_products.length})'), ('zero', 'بدون كمية ($zeroCount)'), ('instock', 'متوفر ($inCount)')])
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _filter2 = id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _filter2 == id ? k123Emerald : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _filter2 == id ? k123Emerald : A2Z.lineOf(context)),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _filter2 == id ? Colors.white : A2Z.inkSoftOf(context))),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          _infoBanner('لا توجد منتجات مطابقة', 'أضف منتجات من الخطوة (١) «إدخال المنتج» أولاً، أو امسح كلمة البحث والفلتر.', k123Emerald)
        else
          for (final p in list)
            _QtyRow123(key: ValueKey('qty-${p.id}-${p.stock}-${p.stockType}'), product: p, onSetQty: (q, {silent = true}) => _setQty(p, q, silent: silent)),
      ],
    );
  }

  // ============================================================
  // ③ التسعير والبيع
  // ============================================================

  List<Product> get _priceFiltered {
    Iterable<Product> list = _products;
    final q = _search3.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((p) => '${p.name} ${p.desc} ${p.barcode}'.toLowerCase().contains(q));
    }
    if (_filter3 == 'unpriced') list = list.where((p) => p.price <= 0);
    if (_filter3 == 'priced') list = list.where((p) => p.price > 0);
    return list.toList();
  }

  Widget _buildPricingTab() {
    final unpriced = _products.where((p) => p.price <= 0).length;
    final priced = _products.where((p) => p.price > 0).length;
    final list = _priceFiltered;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        _infoBanner('٣ سعّر كل منتج بوحدة البيع — والحفظ يُفعّل البيع ويظهر المنتج للزبون', 'سعر التجزئة إجباري، والجملة وجملة الجملة اختيارية بمستوياتها الحالية، وطلب السعر الخاص بقاعدة القفل (سعران مفعّلان على الأقل).', k123Amber),
        const SizedBox(height: 10),
        TextField(
          controller: _search3Ctrl,
          onChanged: (v) => setState(() => _search3 = v),
          decoration: InputDecoration(
            labelText: 'ابحث لتسعير منتج…',
            border: const OutlineInputBorder(),
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _search3.isEmpty ? null : IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () { _search3Ctrl.clear(); setState(() => _search3 = ''); }),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (id, label) in [('all', 'الكل (${_products.length})'), ('unpriced', 'غير مسعّر ($unpriced)'), ('priced', 'مسعّر ($priced)')])
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _filter3 = id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _filter3 == id ? k123Amber : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _filter3 == id ? k123Amber : A2Z.lineOf(context)),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _filter3 == id ? Colors.white : A2Z.inkSoftOf(context))),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          _infoBanner('لا توجد منتجات مطابقة', _search3.isEmpty ? 'أضف منتجات من الخطوة (١) أولاً.' : 'جرّب اسماً آخر أو امسح كلمة البحث.', k123Amber)
        else
          for (final p in list)
            _PricingCard123(
              key: ValueKey('price123-${p.id}-${p.price}-${p.wholesalePrice}-${p.bulkPrice}-${p.isSpecialPrice}-${p.active}-${p.unit}'),
              product: p,
              onSave: ({required unit, required retailText, required wholesaleText, required bulkText, required special}) =>
                  _savePricing(p, unit: unit, retailText: retailText, wholesaleText: wholesaleText, bulkText: bulkText, special: special),
            ),
      ],
    );
  }
}

// ============================================================
// ② صف الكمية — متدرج (− / الرقم / +) بحفظ فوري
// ============================================================
class _QtyRow123 extends StatefulWidget {
  final Product product;
  final Future<void> Function(num qty, {bool silent}) onSetQty;

  const _QtyRow123({super.key, required this.product, required this.onSetQty});

  @override
  State<_QtyRow123> createState() => _QtyRow123State();
}

class _QtyRow123State extends State<_QtyRow123> {
  late final TextEditingController _ctrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final u = p.stepsToUnits(p.stock);
    _ctrl = TextEditingController(text: u == u.roundToDouble() ? u.round().toString() : u.toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Product get p => widget.product;

  Future<void> _change(num delta) async {
    if (_busy) return;
    setState(() => _busy = true);
    final cur = p.stepsToUnits(p.stock);
    final next = (cur + delta) < 0 ? 0 : cur + delta;
    await widget.onSetQty(next, silent: true);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _typed(String v) async {
    if (_busy) return;
    final t = v.trim().replaceAll(',', '.');
    if (t.isEmpty) return;
    final q = double.tryParse(t);
    if (q == null || q < 0) {
      toast(context, 'أدخل رقماً صحيحاً — 0 تعني بدون كمية', error: true);
      _ctrl.text = p.stepsToUnits(p.stock).toString();
      return;
    }
    setState(() => _busy = true);
    await widget.onSetQty(q, silent: false);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sym = symbol123ForProduct(p.emoji);
    final sizes = p.attributeSegments['المقاس'];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('${sym.emoji} ${p.category.isNotEmpty ? p.category : sym.name} • الوحدة: ${p.unit}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                if (sizes != null && sizes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('المقاسات: $sizes', style: TextStyle(fontSize: 10, color: k123Blue, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (p.tracksQuantity)
            Row(
              children: [
                _stepBtn('−', Icons.remove_rounded, A2Z.softBgOf(context), A2Z.inkOf(context), () => _change(-1)),
                const SizedBox(width: 6),
                SizedBox(
                  width: 56,
                  child: TextField(
                    controller: _ctrl,
                    enabled: !_busy,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onSubmitted: _typed,
                    onEditingComplete: () => _typed(_ctrl.text),
                  ),
                ),
                const SizedBox(width: 6),
                _stepBtn('+', Icons.add_rounded, k123Emerald.withValues(alpha: 0.15), k123Emerald, () => _change(1)),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: A2Z.okOf(context).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(p.stockTypeLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
            ),
        ],
      ),
    );
  }

  Widget _stepBtn(String label, IconData icon, Color bg, Color fg, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 16, color: fg),
        ),
      );
}

// ============================================================
// ③ بطاقة التسعير — وحدة البيع + الأسعار + تفعيل البيع
// ============================================================
class _PricingCard123 extends StatefulWidget {
  final Product product;
  final Future<void> Function({
    required String unit,
    required String retailText,
    required String wholesaleText,
    required String bulkText,
    required bool special,
  }) onSave;

  const _PricingCard123({super.key, required this.product, required this.onSave});

  @override
  State<_PricingCard123> createState() => _PricingCard123State();
}

class _PricingCard123State extends State<_PricingCard123> {
  bool _expanded = false;
  bool _busy = false;
  late String _unit;
  late bool _special;
  late final TextEditingController _retailCtrl;
  late final TextEditingController _wholesaleCtrl;
  late final TextEditingController _bulkCtrl;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _unit = p.unit;
    _special = p.isSpecialPrice == 1;
    _retailCtrl = TextEditingController(text: p.price > 0 ? Money.fmt(p.price) : '');
    _wholesaleCtrl = TextEditingController(text: p.wholesalePrice > 0 ? Money.fmt(p.wholesalePrice) : '');
    _bulkCtrl = TextEditingController(text: p.bulkPrice > 0 ? Money.fmt(p.bulkPrice) : '');
    // الملف المرجعي: غير المسعّر يُفتح تلقائياً للتسعير الفوري
    _expanded = p.price <= 0;
  }

  @override
  void dispose() {
    _retailCtrl.dispose();
    _wholesaleCtrl.dispose();
    _bulkCtrl.dispose();
    super.dispose();
  }

  Product get p => widget.product;

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.onSave(unit: _unit, retailText: _retailCtrl.text, wholesaleText: _wholesaleCtrl.text, bulkText: _bulkCtrl.text, special: _special);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (p.price > 0) _expanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sym = symbol123ForProduct(p.emoji);
    final units = units123ForProduct(p.emoji, p.unit);
    final priced = p.price > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _expanded ? k123Amber.withValues(alpha: 0.6) : A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          // ---------- رأس البطاقة ----------
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _Thumb123(product: p),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(
                          p.tracksQuantity ? 'الكمية: ${p.stepsLabel(p.stock)}' : p.stockTypeLabel,
                          style: TextStyle(fontSize: 10.5, color: p.tracksQuantity && p.stock > 0 ? k123Emerald : A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: priced ? k123Emerald.withValues(alpha: 0.10) : k123Amber.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        priced ? '${Money.fmt(p.price)} ر.ي ✅' : 'اضغط للتسعير',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: priced ? k123Emerald : k123Amber),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ---------- التفاصيل: الوحدة + الأسعار الأربعة ----------
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 18),
                  Text('وحدة البيع:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                  const SizedBox(height: 2),
                  Text('وحدات رمز «${sym.name}» — تغيير الوحدة يعني أن الأسعار الجديدة تُحسب بالوحدة الجديدة', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final u in units)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _unit = u),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: _unit == u ? k123Blue : A2Z.surfaceOf(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _unit == u ? k123Blue : A2Z.lineOf(context)),
                            ),
                            child: Text(u, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _unit == u ? Colors.white : A2Z.inkSoftOf(context))),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _retailCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          decoration: const InputDecoration(labelText: 'سعر التجزئة *', hintText: 'مثال: 2500', border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _wholesaleCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          decoration: InputDecoration(labelText: 'سعر الجملة', hintText: 'اختياري — من ${p.minWholesaleUnitsText} ${p.unit}', border: const OutlineInputBorder(), isDense: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _bulkCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          decoration: InputDecoration(labelText: 'جملة الجملة', hintText: 'اختياري — من ${p.minBulkUnitsText} ${p.unit}', border: const OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: p.canUseSpecialPrice ? () => setState(() => _special = !_special) : null,
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: _special ? k123Amber.withValues(alpha: 0.12) : A2Z.softBgOf(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _special ? k123Amber : A2Z.lineOf(context)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _special ? Icons.check_circle_rounded : Icons.workspace_premium_outlined,
                                  size: 16,
                                  color: p.canUseSpecialPrice ? (_special ? k123Amber : A2Z.ink3Of(context)) : A2Z.mutedOf(context),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    p.canUseSpecialPrice ? 'سعر خاص/كميات خاصة' : 'السعر خاص مقفل (سعران مطلوبان)',
                                    maxLines: 2,
                                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: p.canUseSpecialPrice ? A2Z.inkOf(context) : A2Z.mutedOf(context)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: k123Blue, minimumSize: const Size(0, 44)),
                      onPressed: _busy ? null : _save,
                      icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.verified_rounded, size: 18),
                      label: const Text('حفظ التسعير وتفعيل البيع', style: TextStyle(fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// صورة مصغرة مشتركة لبطاقات ③
class _Thumb123 extends StatelessWidget {
  final Product product;
  const _Thumb123({required this.product});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final img = p.displayImage;
    final isReal = img.startsWith('data:') || img.startsWith('http');
    return Container(
      width: 44,
      height: 44,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: A2Z.lineOf(context)),
        color: A2Z.softBgOf(context),
      ),
      child: isReal
          ? (img.startsWith('http')
              ? Image.network(img, width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(p.emoji, style: const TextStyle(fontSize: 20))))
              : Image.memory(base64Decode(img.split(',').last), width: 44, height: 44, fit: BoxFit.cover, gaplessPlayback: true))
          : Center(child: Text(p.emoji, style: const TextStyle(fontSize: 20))),
    );
  }
}
