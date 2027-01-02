// ============================================================
// A2Z HORIZON — واجهة إدارة الموظفين والصلاحيات وفريق العمل
// شاشة مستقلة مخصصة لزر "الموظفين" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/engine.dart' show hashPassword;
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
// merge(v16.53.1): ServerStaffView من main (v16.49–v16.51) بدل MerchantStaffServerView
// بفرعنا — انظر بوابة العرض في build أدناه.
import 'server_staff_view.dart';

class MerchantStaffView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantStaffView({super.key, this.initialStoreId});

  @override
  State<MerchantStaffView> createState() => _MerchantStaffViewState();
}

class _MerchantStaffViewState extends State<MerchantStaffView> {
  int? _selectedStoreId;

  @override
  void initState() {
    super.initState();
    _selectedStoreId = widget.initialStoreId;
  }

  void _showAddStaffModal(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String roleType = 'CASHIER';
    int? targetStoreId = _selectedStoreId ?? (stores.isNotEmpty ? stores.first.id : null);

    bool canSales = true;
    bool canTransfer = false;
    bool canWithdraw = false;
    bool canSettle = false;
    bool canChat = false; // v16.18: صلاحية الرد على دردشات الزبائن

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.85,
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                          Icon(Icons.person_add_alt_1_rounded, color: A2Z.royalBlue, size: 24),
                          SizedBox(width: 8),
                          Text('إضافة موظف وتحديد صلاحياته', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                        ],
                      ),
                      IconButton(icon: const Icon(Icons.close), tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const Divider(height: 20),

                  // الفرع
                  if (stores.length > 1) ...[
                    const Text('تعيين الموظف في الفرع:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: targetStoreId,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      items: stores.map((s) => DropdownMenuItem(value: s.id, child: Text(s.name))).toList(),
                      onChanged: (id) => setMState(() => targetStoreId = id),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // الاسم
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'اسم الموظف الثلاثي',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // رقم الهاتف
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'رقم هاتف الموظف (اسم المستخدم)',
                      prefixIcon: const Icon(Icons.phone_iphone_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // كلمة المرور
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'كلمة مرور الدخول للموظف',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // المسمى الوظيفي (توسيع أدوار الموظفين — تعديلات زياد صورة 8)
                  const Text('الدور الوظيفي ومستوى المسؤولية:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: roleType,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                    items: const [
           DropdownMenuItem(value: 'GENERAL_MANAGER', child: Text('مدير النشاط / إدارة عليا (كامل الصلاحيات)')),
           DropdownMenuItem(value: 'SUPERVISOR', child: Text('مشرف الفرع (متابعة وتشغيل)')),
           DropdownMenuItem(value: 'TREASURER', child: Text('أمين صندوق النشاط (خزينة وتسويات وتوريد)')),
           DropdownMenuItem(value: 'CASHIER', child: Text('كاشير النشاط (نقطة البيع والطلبات)')),
           DropdownMenuItem(value: 'DELIVERY_CAPTAIN', child: Text('كابتن توصيل النشاط (توصيل الطلبات)')),
           DropdownMenuItem(value: 'INVENTORY_MANAGER', child: Text('مسؤول مخازن ومشتريات (المخزون والموردين)')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setMState(() {
                          roleType = val;
                          if (roleType == 'GENERAL_MANAGER') {
                            canSales = true;
                            canTransfer = true;
                            canWithdraw = true;
                            canSettle = true;
                            canChat = true;
                          } else if (roleType == 'SUPERVISOR') {
                            canSales = true;
                            canTransfer = true;
                            canWithdraw = false;
                            canSettle = true;
                            canChat = true;
                          } else if (roleType == 'TREASURER') {
                            canSales = true;
                            canTransfer = true;
                            canWithdraw = true;
                            canSettle = true;
                            canChat = false;
                          } else if (roleType == 'CASHIER') {
                            canSales = true;
                            canTransfer = false;
                            canWithdraw = false;
                            canSettle = false;
                            canChat = true;
                          } else if (roleType == 'DELIVERY_CAPTAIN') {
                            canSales = true;
                            canTransfer = false;
                            canWithdraw = false;
                            canSettle = false;
                            canChat = true;
                          } else if (roleType == 'INVENTORY_MANAGER') {
                            canSales = false;
                            canTransfer = false;
                            canWithdraw = false;
                            canSettle = false;
                            canChat = false;
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // الصلاحيات المالية والتشغيلية المستقلة
                  const Text('الصلاحيات المستقلة (الجزء 2):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.royalBlue)),
                  const SizedBox(height: 4),
                  CheckboxListTile(
                    title: const Text('مشاهدة سجل المبيعات والطلبات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('السماح للموظف بمطابقة الطلبات والبيع الفوري', style: TextStyle(fontSize: 11)),
                    value: canSales,
                    onChanged: (v) => setMState(() => canSales = v ?? true),
                  ),
                  CheckboxListTile(
                    title: const Text('التحويل من محفظة المتجر', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('التحويل المباشر للموردين أو المصاريف التشغيلية', style: TextStyle(fontSize: 11)),
                    value: canTransfer,
                    onChanged: (v) => setMState(() => canTransfer = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('صلاحية السحب البنكي والتسويات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('تقديم طلبات السحب للحساب البنكي الخارجي', style: TextStyle(fontSize: 11)),
                    value: canWithdraw,
                    onChanged: (v) => setMState(() => canWithdraw = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('اعتماد إغلاق الشفت والمطابقة المحاسبية', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    value: canSettle,
                    onChanged: (v) => setMState(() => canSettle = v ?? false),
                  ),
                  // v16.18: صلاحية الرد على دردشات الزبائن — يحددها المالك لكل موظف
                  CheckboxListTile(
                    title: const Text('الرد على دردشات الزبائن', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('متابعة والرد على رسائل الزبائن — نص وصور ورسائل صوتية', style: TextStyle(fontSize: 11)),
                    secondary: const Icon(Icons.forum_outlined, size: 20),
                    value: canChat,
                    onChanged: (v) => setMState(() => canChat = v ?? false),
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty || passCtrl.text.isEmpty) {
                        toast(context, 'يرجى إكمال جميع الحقول المطلوبة', error: true);
                        return;
                      }
                      if (targetStoreId == null) {
                        toast(context, 'يرجى اختيار الفرع', error: true);
                        return;
                      }
                      try {
                        // v16.51: إن كان الهاتف لحساب قائم نضيفه للفريق مباشرة
                        // (دعوة محلية) بدل إنشاء حساب جديد مرفوض لهاتف مسجل
                        final existingUser = await app.repo.userByPhone(phoneCtrl.text.trim());
                        if (existingUser != null) {
                          final r = await app.repo.assignStaffRole(
                            ownerId: app.me!.id,
                            storeId: targetStoreId!,
                            phone: phoneCtrl.text.trim(),
                            roleType: roleType,
                            canViewSales: canSales,
                            canWalletTransfer: canTransfer,
                            canWalletWithdraw: canWithdraw,
                            canSettlement: canSettle,
                            canReplyChat: canChat,
                          );
                          if (!r.ok) throw Exception(r.message);
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          toast(context, 'تمت إضافة ${existingUser.name} إلى فريق الفرع بنجاح');
                          setState(() {});
                          return;
                        }
                        await app.repo.createStaffAccount(
                          ownerId: app.me!.id,
                          storeId: targetStoreId!,
                          name: nameCtrl.text.trim(),
                          phone: phoneCtrl.text.trim(),
                          password: passCtrl.text,
                          roleType: roleType,
                          hashedPassword: hashPassword(passCtrl.text),
                          canViewSales: canSales,
                          canWalletTransfer: canTransfer,
                          canWalletWithdraw: canWithdraw,
                          canSettlement: canSettle,
                          canReplyChat: canChat,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        toast(context, 'تم إنشاء حساب الموظف وتفعيل الصلاحيات بنجاح');
                        setState(() {});
                      } catch (e) {
                        if (!ctx.mounted) return;
                        // رسالة ودية بدل النص الخام للاستثناء
                        final raw = e.toString();
                        toast(
                          context,
                          raw.contains('مسجل')
                              ? 'رقم الهاتف مسجل مسبقاً لحساب آخر — استخدم رقماً مختلفاً'
                              : 'تعذر إنشاء حساب الموظف — تحقق من البيانات وأنك مالك هذا الفرع',
                          error: true,
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: A2Z.royalBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('إنشاء حساب الموظف وتفعيل الصلاحيات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // تعديل بيانات موظف قائم: الاسم/الهاتف/الدور/الصلاحيات — بنفس تخطيط وملصقات نافذة الإضافة
  void _showEditStaffModal(BuildContext context, StaffMemberInfo s) {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController(text: s.name);
    final phoneCtrl = TextEditingController(text: s.phone);
    String roleType = s.roleType;

    // تعبئة الصلاحيات الحالية للموظف كما هي في الدور
    bool canSales = s.canViewSales;
    bool canTransfer = s.canWalletTransfer;
    bool canWithdraw = s.canWalletWithdraw;
    bool canSettle = s.canSettlement;
    bool canChat = s.canReplyChat; // v16.18: صلاحية الرد على دردشات الزبائن

    // نفس قائمة الأدوار/الملصقات المستخدمة في نافذة الإضافة — ونضيف كود الدور الحالي إن كان قديماً خارج القائمة
    final roleItems = <DropdownMenuItem<String>>[
   const DropdownMenuItem(value: 'GENERAL_MANAGER', child: Text('مدير النشاط / إدارة عليا (كامل الصلاحيات)')),
   const DropdownMenuItem(value: 'SUPERVISOR', child: Text('مشرف الفرع (متابعة وتشغيل)')),
   const DropdownMenuItem(value: 'TREASURER', child: Text('أمين صندوق النشاط (خزينة وتسويات وتوريد)')),
   const DropdownMenuItem(value: 'CASHIER', child: Text('كاشير النشاط (نقطة البيع والطلبات)')),
   const DropdownMenuItem(value: 'DELIVERY_CAPTAIN', child: Text('كابتن توصيل النشاط (توصيل الطلبات)')),
   const DropdownMenuItem(value: 'INVENTORY_MANAGER', child: Text('مسؤول مخازن ومشتريات (المخزون والموردين)')),
    ];
    if (!roleItems.any((it) => it.value == roleType)) {
      roleItems.insert(0, DropdownMenuItem(value: roleType, child: Text('${_roleLabel(roleType)} — الدور الحالي')));
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.85,
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                          Icon(Icons.edit_note_rounded, color: A2Z.royalBlue, size: 24),
                          SizedBox(width: 8),
                          Text('تعديل بيانات الموظف وصلاحياته', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                        ],
                      ),
                      IconButton(icon: const Icon(Icons.close), tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const Divider(height: 20),

                  // الاسم
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'اسم الموظف الثلاثي',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // رقم الهاتف
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'رقم هاتف الموظف (اسم المستخدم)',
                      prefixIcon: const Icon(Icons.phone_iphone_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // المسمى الوظيفي — نفس قائمة الأدوار مع تسهيلات جاهزة لكل دور
                  const Text('الدور الوظيفي ومستوى المسؤولية:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: roleType,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                    items: roleItems,
                    onChanged: (val) {
                      if (val != null) {
                        setMState(() {
                          roleType = val;
                          if (roleType == 'GENERAL_MANAGER') {
                            canSales = true;
                            canTransfer = true;
                            canWithdraw = true;
                            canSettle = true;
                            canChat = true;
                          } else if (roleType == 'SUPERVISOR') {
                            canSales = true;
                            canTransfer = true;
                            canWithdraw = false;
                            canSettle = true;
                            canChat = true;
                          } else if (roleType == 'TREASURER') {
                            canSales = true;
                            canTransfer = true;
                            canWithdraw = true;
                            canSettle = true;
                            canChat = false;
                          } else if (roleType == 'CASHIER') {
                            canSales = true;
                            canTransfer = false;
                            canWithdraw = false;
                            canSettle = false;
                            canChat = true;
                          } else if (roleType == 'DELIVERY_CAPTAIN') {
                            canSales = true;
                            canTransfer = false;
                            canWithdraw = false;
                            canSettle = false;
                            canChat = true;
                          } else if (roleType == 'INVENTORY_MANAGER') {
                            canSales = false;
                            canTransfer = false;
                            canWithdraw = false;
                            canSettle = false;
                            canChat = false;
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // الصلاحيات المالية والتشغيلية المستقلة — نفس التسميات
                  const Text('الصلاحيات المستقلة (الجزء 2):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.royalBlue)),
                  const SizedBox(height: 4),
                  CheckboxListTile(
                    title: const Text('مشاهدة سجل المبيعات والطلبات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('السماح للموظف بمطابقة الطلبات والبيع الفوري', style: TextStyle(fontSize: 11)),
                    value: canSales,
                    onChanged: (v) => setMState(() => canSales = v ?? true),
                  ),
                  CheckboxListTile(
                    title: const Text('التحويل من محفظة المتجر', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('التحويل المباشر للموردين أو المصاريف التشغيلية', style: TextStyle(fontSize: 11)),
                    value: canTransfer,
                    onChanged: (v) => setMState(() => canTransfer = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('صلاحية السحب البنكي والتسويات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('تقديم طلبات السحب للحساب البنكي الخارجي', style: TextStyle(fontSize: 11)),
                    value: canWithdraw,
                    onChanged: (v) => setMState(() => canWithdraw = v ?? false),
                  ),
                  CheckboxListTile(
                    title: const Text('اعتماد إغلاق الشفت والمطابقة المحاسبية', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    value: canSettle,
                    onChanged: (v) => setMState(() => canSettle = v ?? false),
                  ),
                  // v16.18: صلاحية الرد على دردشات الزبائن — يحددها المالك لكل موظف
                  CheckboxListTile(
                    title: const Text('الرد على دردشات الزبائن', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    subtitle: const Text('متابعة والرد على رسائل الزبائن — نص وصور ورسائل صوتية', style: TextStyle(fontSize: 11)),
                    secondary: const Icon(Icons.forum_outlined, size: 20),
                    value: canChat,
                    onChanged: (v) => setMState(() => canChat = v ?? false),
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                        toast(context, 'يرجى إكمال الاسم ورقم الهاتف', error: true);
                        return;
                      }
                      try {
                        final res = await app.repo.updateStaffMember(
                          storeId: s.storeId,
                          userId: s.userId,
                          name: nameCtrl.text.trim(),
                          phone: phoneCtrl.text.trim(),
                          roleType: roleType,
                          canViewSales: canSales,
                          canWalletTransfer: canTransfer,
                          canWalletWithdraw: canWithdraw,
                          canSettlement: canSettle,
                          canReplyChat: canChat,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        toast(context, res.message, error: !res.ok);
                        if (res.ok) {
                          // تحديث القائمة فوراً — نفس آلية التحديث بعد الإضافة والإزالة
                          app.bump();
                          setState(() {});
                        }
                      } catch (_) {
                        if (!ctx.mounted) return;
                        toast(context, 'تعذر حفظ التعديلات — أعد المحاولة', error: true);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: A2Z.royalBlue,
                      foregroundColor: Colors.white,
                      // v16.29.1 (QA): ارتفاع ≥44 صريح (كان 34)
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('حفظ تعديلات الموظف', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // حذف موظف من الفريق (حذف تسجيل عضويته في merchant_roles) — بتأكيد وخطورة واضحة.
  // حساب الموظف الشخصي يبقى في A2Z لكنه يفقد دخول بوابة العمل لهذا الفرع فوراً.
  Future<void> _confirmDeleteMember(BuildContext context, StaffMemberInfo s) async {
    final app = context.read<AppState>();
    final storeLabel = s.storeName.isNotEmpty ? s.storeName : 'المركز الرئيسي';
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف الموظف من الفريق',
      message: 'سيُحذف «${s.name}» (${_roleLabel(s.roleType)}) من فريق $storeLabel ويفقد الدخول إلى بوابة العمل فوراً. يبقى حسابه الشخصي في A2Z كما هو.',
      confirmLabel: 'حذف من الفريق',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.person_remove_rounded,
    );
    if (!ok || !context.mounted) return;
    try {
      // معرّف سجل الدور نفسه (وليس معرّف المستخدم) هو ما يُحذف من merchant_roles
      final row = await app.repo.staffPermissions(userId: s.userId, storeId: s.storeId);
      final entryId = row?['id'] as int?;
      if (entryId == null) {
        if (!context.mounted) return;
        toast(context, 'لم يُعثر على تسجيل العضوية — ربما حُذفت مسبقاً', error: true);
        setState(() {});
        return;
      }
      await app.repo.removeStaffRole(entryId);
      if (!context.mounted) return;
      toast(context, 'حُذف «${s.name}» من فريق $storeLabel');
      app.bump();
      setState(() {});
    } catch (_) {
      if (!context.mounted) return;
      toast(context, 'تعذر حذف الموظف — أعد المحاولة', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    // merge(v16.53.1): الجلسة الخادمية الحية → ServerStaffView من main (v16.49–v16.51):
    // أحدث وأكمل من MerchantStaffServerView بفرعنا — يغطي عقد الدعوات v3 نفسه
    // (staff-team/invite/respond/cancel/grant-review/remove-staff) + الإضافة اليدوية
    // (v16.50) + تعديل الدور + تبويب «دعواتي» للموظف غير المالك. نُبقي تحسّنَ فرعنا:
    // شرط «الخادم متصل» (serverOnline) فيسقط القسم إلى الإدارة المحلية عند انقطاع
    // الخادم بدل شاشة خطأ؛ ولم نُبقِ قيد «المالك فقط» لأن main فتح الشاشة للموظف ليرى دعواته.
    if (app.hasServerSession && app.serverOnline) {
      return ServerStaffView(initialStoreId: widget.initialStoreId?.toString());
    }
    final me = app.me!;

    return Scaffold(
      // الثيم الرسمي: A2ZAppBar يتبع الوضع الفاتح/الليلي بدل الكحلي الثابت الذي كان يكسر الثيم
      appBar: A2ZAppBar(title: 'إدارة الموظفين وفريق العمل', subtitle: 'إضافة وتعديل وصلاحيات فريق المتجر'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          app.repo.storeStaffWithPermissions(me.id),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل فريق العمل…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل بيانات الموظفين', onRetry: () => setState(() {}));
          }
          final stores = snap.data![0] as List<Store>;
          final staff = snap.data![1] as List<StaffMemberInfo>;

          final filteredStaff = _selectedStoreId != null
              ? staff.where((s) => s.storeId == _selectedStoreId).toList()
              : staff;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // كارت الترويسة — جراديانت الثيم الملكي بدل ألوان كحلية ثابتة تنكسر ليلياً
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: A2Z.royalBlueGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: A2ZShadow.card(context),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
                      child: const Icon(Icons.people_alt_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('فريق العمل والصلاحيات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text('إجمالي الموظفين المسجلين: ${staff.length} موظف', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
                        ],
                      ),
                    ),
                    // v16.29.1 (QA): زر «إضافة موظف» بارتفاع لمس ≥44 و tooltip (كان 32) + تسمية واضحة
                    Tooltip(
                      message: 'إضافة موظف جديد وتحديد صلاحياته',
                      child: ElevatedButton.icon(
                        onPressed: () => _showAddStaffModal(context, stores),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: A2Z.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('إضافة موظف', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // فلتر الفروع
              if (stores.length > 1) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('تصفية حسب الفرع:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    DropdownButton<int?>(
                      value: _selectedStoreId,
                      underline: const SizedBox(),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('كافة الفروع')),
                        ...stores.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))),
                      ],
                      onChanged: (id) => setState(() => _selectedStoreId = id),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],

              // قائمة الموظفين
              if (filteredStaff.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.people_outline, size: 54, color: A2Z.ink3Of(context)),
                      const SizedBox(height: 12),
                      const Text('لا يوجد موظفون مسجلون حالياً', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      const SizedBox(height: 6),
                      Text('اضغط على «إضافة موظف» لإنشاء حسابات الكاشير والمشرفين', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                )
              else
                ...filteredStaff.map((s) => Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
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
                            children: [
                              CircleAvatar(
                                backgroundColor: A2Z.softBgOf(context),
                                // v16.29.1 (QA): أيقونة Material بدل الإيموجي
                                child: Icon(_roleIcon(s.roleType), size: 18, color: A2Z.brandTextOf(context)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: A2Z.softBgOf(context),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              _roleLabel(s.roleType),
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: A2Z.brandTextOf(context)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text('هاتف: ${s.phone} • ${s.storeName}', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                                  ],
                                ),
                              ),
                              // تعديل بيانات الموظف وصلاحياته (تحكم كامل: تعديل/حذف)
                              IconButton(
                                tooltip: 'تعديل بيانات الموظف',
                                icon: Icon(Icons.edit_rounded, size: 20, color: A2Z.inkSoftOf(context)),
                                onPressed: () => _showEditStaffModal(context, s),
                              ),
                              // حذف العضو من الفريق بتأكيد — زر واضح بدل قائمة منسدلة مدفونة
                              IconButton(
                                tooltip: 'حذف من الفريق',
                                icon: Icon(Icons.delete_forever_rounded, size: 21, color: A2Z.destructiveOf(context)),
                                onPressed: () => _confirmDeleteMember(context, s),
                              ),
                            ],
                          ),
                          const Divider(height: 18),
                          // حالة النشاط + رقاقات الصلاحيات الممنوحة
                          Row(
                            children: [
                              // v16.51: حالة نشاط حساب الموظف من جدول المستخدمين
                              FutureBuilder<User?>(
                                future: app.repo.userById(s.userId),
                                builder: (context, us) {
                                  final status = us.data?.status ?? UserStatus.active;
                                  final active = status == UserStatus.active;
                                  final label = active ? 'نشط' : (status == UserStatus.suspended ? 'موقوف' : 'قيد التحقق');
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: active ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: active ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.warnOf(context).withValues(alpha: 0.4)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(active ? Icons.check_circle_rounded : Icons.pause_circle_rounded, size: 12, color: active ? A2Z.okOf(context) : A2Z.warnOf(context)),
                                        const SizedBox(width: 4),
                                        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: active ? A2Z.okOf(context) : A2Z.warnOf(context))),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _buildPermChip(context, 'مبيعات', s.canViewSales),
                                    _buildPermChip(context, 'تحويل محفظة', s.canWalletTransfer),
                                    _buildPermChip(context, 'سحب بنكي', s.canWalletWithdraw),
                                    _buildPermChip(context, 'تسويات', s.canSettlement),
                                    _buildPermChip(context, 'دردشات الزبائن', s.canReplyChat),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )),
            ],
          );
        },
      ),
    );
  }

  // رقاقة صلاحية متوافقة مع الوضع الليلي — ألوان من الثيم بدل الثوابت الفاتحة
  Widget _buildPermChip(BuildContext context, String label, bool granted) {
    final Color bg = granted ? A2Z.okSoftOf(context) : A2Z.softBgOf(context);
    final Color fg = granted ? A2Z.okOf(context) : A2Z.inkSoftOf(context);
    final Color border = granted ? A2Z.okOf(context) : A2Z.lineOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(granted ? Icons.check_circle_rounded : Icons.cancel_outlined, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  String _roleLabel(String role) {
    switch (role) {
      case 'GENERAL_MANAGER':
        return 'مدير النشاط / إدارة عليا';
      case 'SUPERVISOR':
      case 'MANAGER':
        return 'مشرف فرع';
      case 'TREASURER':
        return 'أمين صندوق';
      case 'CASHIER':
        return 'كاشير';
      case 'DRIVER':
      case 'DELIVERY_CAPTAIN':
        return 'كابتن توصيل';
      case 'OWNER':
        return 'مالك النشاط';
      case 'INVENTORY_MANAGER':
      case 'INVENTORY':
        return 'مخازن ومشتريات';
      default:
        // لا نعرض كود الدور الخام (مثل DRIVER) للمستخدم — نرجع تسميته العربية إن وُجدت
        return Roles.labels[role] ?? role;
    }
  }

  // v16.29.1 (QA): أيقونات Material بدل الإيموجي لأدوار الموظفين
  IconData _roleIcon(String role) {
    switch (role) {
      case 'GENERAL_MANAGER':
        return Icons.admin_panel_settings_rounded;
      case 'SUPERVISOR':
      case 'MANAGER':
        return Icons.assignment_ind_rounded;
      case 'TREASURER':
        return Icons.savings_rounded;
      case 'CASHIER':
        return Icons.point_of_sale_rounded;
      case 'DRIVER':
      case 'DELIVERY_CAPTAIN':
        return Icons.two_wheeler_rounded;
      case 'OWNER':
        return Icons.workspace_premium_rounded;
      case 'INVENTORY_MANAGER':
      case 'INVENTORY':
        return Icons.inventory_2_rounded;
      default:
        return Icons.person_rounded;
    }
  }
}
