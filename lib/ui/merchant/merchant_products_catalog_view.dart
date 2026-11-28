// ============================================================
// A2Z HORIZON — واجهة كتالوج المنتجات والتسعير
// شاشة مستقلة مخصصة لزر "المنتجات" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';

class MerchantProductsCatalogView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantProductsCatalogView({super.key, this.initialStoreId});

  @override
  State<MerchantProductsCatalogView> createState() => _MerchantProductsCatalogViewState();
}

class _MerchantProductsCatalogViewState extends State<MerchantProductsCatalogView> {
  String _selectedCategory = 'الكل';
  String _searchQ = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showAddProductModal(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final catCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final wholesalePriceCtrl = TextEditingController();
    final wholesaleMinCtrl = TextEditingController(text: '6');
    final bulkPriceCtrl = TextEditingController();
    final bulkMinCtrl = TextEditingController(text: '24');
    final stockCtrl = TextEditingController(text: '20');
    final unitCtrl = TextEditingController(text: 'حبة');
    final barcodeCtrl = TextEditingController();
    final selectedSizes = <String>{};
    final selectedColors = <String>{};
    String selectedPhotoEmoji = '📦';
    int? selectedStoreId = widget.initialStoreId ?? (stores.isNotEmpty ? stores.first.id : null);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.90,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.add_box_rounded, color: A2Z.royalBlue, size: 24),
                          SizedBox(width: 8),
                          Text('إضافة منتج جديد وتخصيص التسعير', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        ],
                      ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const Divider(height: 20),

                  // المتجر / الفرع
                  if (stores.length > 1) ...[
                    const Text('إضافة للمتجر / الفرع:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: selectedStoreId,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      items: stores.map((s) => DropdownMenuItem(value: s.id, child: Text(s.name))).toList(),
                      onChanged: (id) => setMState(() => selectedStoreId = id),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // الاسم
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'اسم المنتج',
                      prefixIcon: const Icon(Icons.shopping_bag_outlined),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // الوصف والمواصفات (تعديلات زياد صورة 3 و 4)
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'وصف ومواصفات المنتج (الماركة، الخامة، الاستخدام)',
                      hintText: 'مثال: فستان سهرة تركي فاخر، قماش حرير طبيعي…',
                      prefixIcon: const Icon(Icons.description_outlined),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // التصنيف والوحدة
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: catCtrl,
                          decoration: InputDecoration(
                            labelText: 'التصنيف / الفئة',
                            hintText: 'مثال: مواد غذائية',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: unitCtrl,
                          decoration: InputDecoration(
                            labelText: 'وحدة البيع',
                            hintText: 'حبة / كجم / كرتون',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // سعر التجزئة والمخزون
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'سعر التجزئة (ر.ي)',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: stockCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'الكمية الافتتاحية',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // شرائح أسعار الجملة وجملة الجملة (الجزء 3)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('شرائح البيع المتدرج (الجملة وجملة الجملة) 📦', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF1E40AF))),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: wholesalePriceCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'سعر الجملة (ر.ي)', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: wholesaleMinCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'الحد الأدنى للجملة', isDense: true),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: bulkPriceCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'سعر جملة الجملة (ر.ي)', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: bulkMinCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'حد أدنى جملة الجملة', isDense: true),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // الباركود
                  // خيارات المقاسات والألوان بحسب نوع البضاعة (ملابس، أحذية، مستحضرات، مفروشات، منزلية)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.style_outlined, size: 18, color: Color(0xFF0D47A1)),
                            SizedBox(width: 6),
                            Text('خيارات السلعة (المقاسات، الألوان، والأيقونة):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('المقاسات المتاحة (اختر ما يناسب بضاعتك):', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: ['S', 'M', 'L', 'XL', 'XXL', '38', '39', '40', '41', '42', '43', '44', 'وسط', 'كبير'].map((sz) {
                            final isSel = selectedSizes.contains(sz);
                            return FilterChip(
                              label: Text(sz, style: TextStyle(fontSize: 11, color: isSel ? Colors.white : Colors.black87, fontWeight: isSel ? FontWeight.bold : FontWeight.normal)),
                              selected: isSel,
                              selectedColor: const Color(0xFF0D47A1),
                              onSelected: (val) {
                                setMState(() {
                                  if (val) {
                                    selectedSizes.add(sz);
                                  } else {
                                    selectedSizes.remove(sz);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Text('الألوان المتاحة:', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: ['أسود', 'أبيض', 'كحلي', 'بيج', 'بني', 'رمادي', 'أحمر', 'أزرق', 'ذهبي', 'وردي'].map((col) {
                            final isSel = selectedColors.contains(col);
                            return FilterChip(
                              label: Text(col, style: TextStyle(fontSize: 11, color: isSel ? Colors.white : Colors.black87, fontWeight: isSel ? FontWeight.bold : FontWeight.normal)),
                              selected: isSel,
                              selectedColor: const Color(0xFF0D47A1),
                              onSelected: (val) {
                                setMState(() {
                                  if (val) {
                                    selectedColors.add(col);
                                  } else {
                                    selectedColors.remove(col);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Text('أيقونة السلعة المرئية:', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          children: ['👕', '👟', '👗', '👠', '💄', '🧴', '🛋️', '📱', '🥘', '📦'].map((em) {
                            final isSel = selectedPhotoEmoji == em;
                            return InkWell(
                              onTap: () => setMState(() => selectedPhotoEmoji = em),
                              child: Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: isSel ? const Color(0xFFDBEAFE) : Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: isSel ? const Color(0xFF0D47A1) : Colors.black12, width: isSel ? 2 : 1),
                                ),
                                child: Text(em, style: const TextStyle(fontSize: 18)),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: barcodeCtrl,
                          decoration: InputDecoration(
                            labelText: 'الباركود (اختياري)',
                            prefixIcon: const Icon(Icons.qr_code_scanner),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: () {
                          barcodeCtrl.text = '629${DateTime.now().millisecondsSinceEpoch.toString().substring(4)}';
                        },
                        icon: const Icon(Icons.auto_fix_high, size: 16),
                        label: const Text('توليد آلي'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      final price = int.tryParse(priceCtrl.text.trim());
                      if (name.isEmpty || price == null || price <= 0) {
                        toast(context, 'يرجى إدخال اسم وسعر المنتج بشكل صحيح', error: true);
                        return;
                      }
                      if (selectedStoreId == null) {
                        toast(context, 'يرجى تحديد المتجر/الفرع', error: true);
                        return;
                      }
                      final db = await app.repo.db;
                      await db.insert('products', {
                        'storeId': selectedStoreId!,
                        'name': name,
                        'desc': descCtrl.text.trim(),
                        'category': catCtrl.text.trim().isNotEmpty ? catCtrl.text.trim() : 'عام',
                        'price': price * 100, // تحويل للفلوس
                        'wholesalePrice': (int.tryParse(wholesalePriceCtrl.text.trim()) ?? 0) * 100,
                        'wholesaleMinQty': int.tryParse(wholesaleMinCtrl.text.trim()) ?? 6,
                        'bulkPrice': (int.tryParse(bulkPriceCtrl.text.trim()) ?? 0) * 100,
                        'bulkMinQty': int.tryParse(bulkMinCtrl.text.trim()) ?? 24,
                        'stock': int.tryParse(stockCtrl.text.trim()) ?? 20,
                        'unit': unitCtrl.text.trim().isNotEmpty ? unitCtrl.text.trim() : 'حبة',
                        'barcode': barcodeCtrl.text.trim(),
                        'emoji': selectedPhotoEmoji,
                        'variants': (selectedSizes.isNotEmpty || selectedColors.isNotEmpty)
                            ? 'المقاسات: ${selectedSizes.join(", ")} | الألوان: ${selectedColors.join(", ")}'
                            : '',
                        'active': 1,
                      });
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      toast(context, 'تمت إضافة المنتج بنجاح ✓');
                      setState(() {});
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: A2Z.royalBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('حفظ المنتج الجديد ✓', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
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
    final me = app.me!;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('كتالوج المنتجات والتسعير', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        backgroundColor: A2Z.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          app.repo.allMerchantProducts(me.id),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final stores = snap.data![0] as List<Store>;
          final allProducts = snap.data![1] as List<Product>;

          final categories = ['الكل', ...allProducts.map((p) => p.category).where((c) => c.isNotEmpty).toSet()];

          final filtered = allProducts.where((p) {
            if (_selectedCategory != 'الكل' && p.category != _selectedCategory) return false;
            if (_searchQ.isNotEmpty) {
              final q = _searchQ.trim().toLowerCase();
              final match = p.name.toLowerCase().contains(q) || p.barcode.contains(q);
              if (!match) return false;
            }
            return true;
          }).toList();

          return Column(
            children: [
              // 1. شريط البحث والأزرار العلوية
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: InputDecoration(
                              hintText: 'ابحث بالاسم أو الباركود…',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                            ),
                            onChanged: (v) => setState(() => _searchQ = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () => _showAddProductModal(context, stores),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: A2Z.royalBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('منتج جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // شريط الفئات
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (ctx, i) {
                          final c = categories[i];
                          final active = _selectedCategory == c;
                          return InkWell(
                            onTap: () => setState(() => _selectedCategory = c),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: active ? A2Z.royalBlue : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                c,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                                  color: active ? Colors.white : const Color(0xFF475569),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // 2. قائمة المنتجات
              Expanded(
                child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 54, color: Colors.grey),
                          const SizedBox(height: 12),
                          const Text('لا توجد منتجات مسجلة في هذا التصنيف', style: TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () => _showAddProductModal(context, stores),
                            child: const Text('إضافة منتج الآن +'),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final p = filtered[i];
                        final isAvail = p.active == 1;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: ProductMediaImage(category: p.category, name: p.name, size: 65),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                                        ),
                                        Switch(
                                          value: isAvail,
                                          activeThumbColor: A2Z.royalBlue,
                                          onChanged: (v) async {
                                            final db = await app.repo.db;
                                            await db.rawUpdate('UPDATE products SET active = ? WHERE id = ?', [v ? 1 : 0, p.id]);
                                            setState(() {});
                                          },
                                        ),
                                      ],
                                    ),
                                    Text('${p.category} • المخزون: ${p.stock} ${p.unit}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Text('${Money.fmt(p.price)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF0D47A1))),
                                        if (p.hasWholesale) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(4)),
                                            child: Text('جملة: ${Money.fmt(p.wholesalePrice)} (+${p.wholesaleMinQty})', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
              ),
            ],
          );
        },
      ),
    );
  }
}
