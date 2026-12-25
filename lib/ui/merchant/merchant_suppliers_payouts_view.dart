// ============================================================
// A2Z HORIZON — شبكة الموردين والتوريدات وسحب الأرباح للتاجر
// مطابقة تامة 100% مع Next.js: merchant-portal.tsx (SuppliersTab, SupplyTab, PayoutSheet)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'merchant_supplier_invoices_view.dart';

class MerchantSuppliersPayoutsView extends StatefulWidget {
  final int initialTab;
  const MerchantSuppliersPayoutsView({super.key, this.initialTab = 0});

  @override
  State<MerchantSuppliersPayoutsView> createState() => _MerchantSuppliersPayoutsViewState();
}

class _MerchantSuppliersPayoutsViewState extends State<MerchantSuppliersPayoutsView> {
  late int _activeTab;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.hasServerSession) {
      // الجلسة المتصلة: فواتير الموردين المعتمدة وسدادها — مسار الخادم
      return MerchantSupplierInvoicesView();
    }
    return Scaffold(
      appBar: const A2ZAppBar(
        title: 'الموردون والتوريدات وسحب الأرباح',
      ),
      body: Column(
        children: [
          // شريط التبويبات الثلاثة
          Container(
            color: A2Z.surfaceOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.handshake_outlined, size: 18),
                  label: Text('سداد الموردين'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.outbox_outlined, size: 18),
                  label: Text('توريدات الفروع'),
                ),
                ButtonSegment(
                  value: 2,
                  icon: Icon(Icons.account_balance_outlined, size: 18),
                  label: Text('سحب الأرباح'),
                ),
              ],
              selected: {_activeTab},
              onSelectionChanged: (set) => setState(() => _activeTab = set.first),
            ),
          ),
          const Divider(height: 1),

          // المحتوى
          Expanded(
            child: IndexedStack(
              index: _activeTab,
              children: const [
                _SuppliersSettlementTab(),
                _BranchSupplyTab(),
                _PayoutsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 1) تبويب سداد الموردين — تاجر لتاجر (One-Cash Style)
// ============================================================
class _SuppliersSettlementTab extends StatefulWidget {
  const _SuppliersSettlementTab();

  @override
  State<_SuppliersSettlementTab> createState() => _SuppliersSettlementTabState();
}

class _SuppliersSettlementTabState extends State<_SuppliersSettlementTab> {
  final TextEditingController _toPhoneCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();

  int? _selectedStoreId;
  List<Map<String, dynamic>>? _previewLines;
  String _recipientName = '';
  bool _busy = false;
  String? _successEntryCode;
  // إصلاح تدقيق الويب: future مخزن + حالة خطأ مرئية (بدل بنائه في build)
  Future<List<dynamic>>? _load;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final app = context.read<AppState>();
    final me = app.me!;
    _load = Future.wait([
      app.repo.myStores(me.id),
      app.repo.pockets(me.id),
    ]);
  }

  @override
  void dispose() {
    _toPhoneCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return FutureBuilder<List<dynamic>>(
      future: _load,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(error: '${snap.error}', onRetry: () => setState(_reload));
        }
        if (!snap.hasData) return const LoadingView();
        final stores = (snap.data![0] as List<Store>?) ?? [];
        final pockets = (snap.data![1] as List<Pocket>?) ?? [];
        final mainPocket = pockets.isNotEmpty ? pockets.first : null;
        final availableBal = mainPocket?.balance ?? 0;

        if (stores.isEmpty) {
          return const Center(
            child: EmptyState(
              icon: '🤝',
              title: 'لا مراكز تجارية مسجلة بعد',
              sub: 'سجّل مركز تاجر أولاً من تبويب الفروع لتتمكن من سداد حسابات مورديك',
            ),
          );
        }

        _selectedStoreId ??= stores.first.id;

        if (_successEntryCode != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: A2Z.okSoftOf(context),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.check_circle, color: A2Z.okOf(context), size: 40),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'تم سداد المورّد بنجاح',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: A2Z.inkOf(context)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'رقم القيد المحاسبي المزدوج: $_successEntryCode',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.primaryOf(context)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'تم تحويل المبلغ فوراً إلى المركز التجاري للمورّد مع إشعار بالعملية',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: A2Z.primaryOf(context),
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          setState(() {
                            _successEntryCode = null;
                            _amountCtrl.clear();
                            _noteCtrl.clear();
                            _toPhoneCtrl.clear();
                            _previewLines = null;
                          });
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('سداد مورد آخر'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHead(
              icon: '🤝',
              title: 'سداد الموردين — تاجر لتاجر',
              sub: 'ادفع لمورّدك مباشرة من حساب مركزك التجاري بعملة واحدة وبحماية محاسبية كاملة (نمط One Cash)',
            ),
            const SizedBox(height: 12),

            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // من متجر / مركز
                    DropdownButtonFormField<int>(
                      initialValue: _selectedStoreId,
                      decoration: const InputDecoration(
                        labelText: 'اسدد من مركز',
                        prefixIcon: Icon(Icons.storefront, color: A2Z.primary),
                      ),
                      items: stores.map((s) {
                        return DropdownMenuItem<int>(
                          value: s.id,
                          child: Text(
                            '${s.name} ${s.isBranch ? "(فرع)" : "(مركز)"}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedStoreId = val;
                            _previewLines = null;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // هاتف مالك مركز المورد
                    TextField(
                      controller: _toPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'هاتف مالك مركز المورّد',
                        hintText: '770000009',
                        prefixIcon: Icon(Icons.phone_android, color: A2Z.primary),
                        helperText: 'يجب أن يكون مالك مركز تاجر معتمد بنفس العملة',
                      ),
                      onChanged: (_) => setState(() => _previewLines = null),
                    ),
                    const SizedBox(height: 14),

                    // المبلغ
                    TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ المطلوب سداده',
                        prefixIcon: const Icon(Icons.payments_outlined, color: A2Z.primary),
                        suffixText: 'ر.ي',
                        helperText: 'الرصيد المتاح بالمحفظة: ${Money.fmt(availableBal)} ر.ي',
                      ),
                      onChanged: (_) => setState(() => _previewLines = null),
                    ),
                    const SizedBox(height: 14),

                    // البيان
                    TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'البيان أو رقم الفاتورة (اختياري)',
                        hintText: 'فاتورة مواد غذائية — شهر أكتوبر',
                        prefixIcon: Icon(Icons.description_outlined, color: A2Z.primary),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // جدول معاينة الأثر المحاسبي المزدوج
                    if (_previewLines != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: A2Z.infoSoftOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.receipt_long, color: A2Z.primaryOf(context), size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'ملخص السداد لمورّد «$_recipientName»:',
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.primaryOf(context)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ..._previewLines!.map((l) {
                              final side = (l['side'] ?? '') as String;
                              final isDebit = side.toUpperCase() == 'DEBIT';
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: _buildLedgerRow(
                                  '• ${l["accountName"] ?? l["account"]}',
                                  '${l["amount"]} ${l["currency"]}',
                                  isDebit: isDebit,
                                ),
                              );
                            }),
                            const Divider(height: 12),
                            Text(
                              '✓ السداد متوازن ومطابق — مباشر بدون عمولات إضافية',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.okOf(context)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // أزرار التحكم
                    if (_previewLines == null)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: A2Z.primaryOf(context),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          final amt = Money.parse(_amountCtrl.text);
                          if (amt <= 0) {
                            toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                            return;
                          }
                          if (amt > availableBal) {
                            toast(context, 'رصيد المحفظة غير كافٍ لسداد هذا المبلغ', error: true);
                            return;
                          }
                          if (_toPhoneCtrl.text.trim().isEmpty) {
                            toast(context, 'أدخل رقم هاتف المورّد', error: true);
                            return;
                          }
                          final r = await app.orders.b2bPay(
                            fromMerchantId: me.id,
                            toPhone: _toPhoneCtrl.text.trim(),
                            amount: amt,
                            note: _noteCtrl.text,
                            preview: true,
                          );
                          if (!context.mounted) return;
                          if (!r.ok) {
                            toast(context, r.message, error: true);
                            return;
                          }
                          setState(() {
                            _previewLines = (r.data['preview'] as List?)?.cast<Map<String, dynamic>>();
                            _recipientName = (r.data['toName'] as String?) ?? '';
                          });
                        },
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('معاينة القيد المزدوج للسداد →', style: TextStyle(fontWeight: FontWeight.w900)),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => setState(() => _previewLines = null),
                              child: const Text('رجوع وتعديل'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: A2Z.okOf(context),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      setState(() => _busy = true);
                                      final amt = Money.parse(_amountCtrl.text);
                                      final res = await app.orders.b2bPay(
                                        fromMerchantId: me.id,
                                        toPhone: _toPhoneCtrl.text.trim(),
                                        amount: amt,
                                        note: _noteCtrl.text,
                                        preview: false,
                                      );
                                      setState(() => _busy = false);
                                      if (!context.mounted) return;
                                      if (res.ok) {
                                        final code = (res.data['entryNumber'] ?? 'SUP-${DateTime.now().millisecondsSinceEpoch % 1000000}') as String;
                                        setState(() => _successEntryCode = code);
                                        app.bump();
                                      } else {
                                        toast(context, res.message, error: true);
                                      }
                                    },
                              icon: _busy
                                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                                  : const Icon(Icons.check_circle_outline),
               label: const Text('تأكيد السداد المباشر للمورد ', style: TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLedgerRow(String title, String amount, {required bool isDebit}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: isDebit ? A2Z.badSoftOf(context) : A2Z.okSoftOf(context),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '${isDebit ? '-' : '+'} $amount',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: isDebit ? A2Z.destructiveOf(context) : A2Z.okOf(context),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// 2) تبويب التوريد من الفرع للمركز (Branch-to-Center Supply Invoicing)
// ============================================================
class _BranchSupplyTab extends StatefulWidget {
  const _BranchSupplyTab();

  @override
  State<_BranchSupplyTab> createState() => _BranchSupplyTabState();
}

class _BranchSupplyTabState extends State<_BranchSupplyTab> {
  // إصلاح تدقيق الويب: future مخزن + حالة خطأ مرئية
  Future<List<dynamic>>? _load;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final app = context.read<AppState>();
    final me = app.me!;
    _load = Future.wait([
      app.repo.myStores(me.id),
      app.repo.supplyRequests(),
      app.repo.pockets(me.id),
    ]);
  }

  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  int? _selectedBranchId;
  int? _selectedHqId;
  bool _busy = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return FutureBuilder<List<dynamic>>(
      future: _load,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(error: '${snap.error}', onRetry: () => setState(_reload));
        }
        if (!snap.hasData) return const LoadingView();
        final stores = snap.data![0] as List<Store>;
        final reqs = snap.data![1] as List<SupplyRequest>;

        final branches = stores.where((s) => s.isBranch).toList();
        final hqs = stores.where((s) => !s.isBranch).toList();

        final pendingCount = reqs.where((r) => r.status == 'PENDING_APPROVAL').length;
        final executedCount = reqs.where((r) => r.status == 'EXECUTED').length;
        final rejectedCount = reqs.where((r) => r.status == 'REJECTED').length;

        _selectedBranchId ??= branches.isNotEmpty ? branches.first.id : (stores.isNotEmpty ? stores.first.id : null);
        _selectedHqId ??= hqs.isNotEmpty ? hqs.first.id : (stores.isNotEmpty ? stores.first.id : null);
        // v16.30 (QA — P1): رصيد الفرع المصدر هو stores.balance — كان العرض والتحقق
        // يعتمدان جيب التاجر الرئيسي فيُقبل طلب توريد أكبر من رصيد الفرع
        final selectedBranch = stores.where((s) => s.id == _selectedBranchId).toList();
        final int branchBal = selectedBranch.isNotEmpty ? selectedBranch.first.balance : 0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHead(
              icon: '📤',
              title: 'التوريد من الفرع للمركز',
              sub: 'المركز يطلب — ومدير صندوق الفرع هو الوحيد المخول بالموافقة لنقل الرصيد',
            ),
            const SizedBox(height: 12),

            // بلاطات الإحصائيات الأربعة
            Row(
              children: [
                Expanded(child: _buildStatTile('إجمالي الطلبات', '${reqs.length}', Icons.receipt_long, A2Z.primaryOf(context))),
                const SizedBox(width: 8),
                Expanded(child: _buildStatTile('قيد الموافقة', '$pendingCount', Icons.hourglass_top, A2Z.warnOf(context))),
                const SizedBox(width: 8),
                Expanded(child: _buildStatTile('منفذة', '$executedCount', Icons.check_circle, A2Z.okOf(context))),
                const SizedBox(width: 8),
                Expanded(child: _buildStatTile('مرفوضة', '$rejectedCount', Icons.cancel, A2Z.destructiveOf(context))),
              ],
            ),
            const SizedBox(height: 16),

            // نموذج طلب التوريد
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
          const Text('طلب توريد جديد ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text('اختر الفرع وحدد المبلغ المراد توريده لصندوق المركز', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 14),

                    // اختيار الفرع
                    DropdownButtonFormField<int>(
                      initialValue: _selectedBranchId,
                      decoration: const InputDecoration(labelText: 'الفرع المصدر للتوريد'),
                      items: stores.map((s) {
                        return DropdownMenuItem<int>(
                          value: s.id,
                          child: Text(
                            '${s.name} ${s.isBranch ? "(فرع)" : "(مركز)"}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) => setState(() => _selectedBranchId = val),
                    ),
                    const SizedBox(height: 12),

                    // المبلغ
                    TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'مبلغ التوريد المطلوب',
                        suffixText: 'ر.ي',
                        helperText: 'رصيد الفرع المصدر: ${Money.fmt(branchBal)} ر.ي',
                      ),
                    ),
                    const SizedBox(height: 12),

                    // البيان
                    TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظة التوريد (اختياري)',
                        hintText: 'توريد أسبوعي لمبيعات الفرع',
                      ),
                    ),
                    const SizedBox(height: 16),

                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _busy
                          ? null
                          : () async {
                              final amt = Money.parse(_amountCtrl.text);
                              if (amt <= 0) {
                                toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                                return;
                              }
                              if (_selectedBranchId == null || _selectedHqId == null) {
                                toast(context, 'اختر الفرع والمركز', error: true);
                                return;
                              }
                              if (amt > branchBal) {
                                toast(context, 'المبلغ يتجاوز رصيد الفرع المصدر (${Money.fmt(branchBal)} ر.ي)', error: true);
                                return;
                              }
                              setState(() => _busy = true);
                              final res = await app.repo.createSupplyRequest(
                                branchStoreId: _selectedBranchId!,
                                hqStoreId: _selectedHqId!,
                                amount: amt,
                              );
                              setState(() => _busy = false);
                              if (!context.mounted) return;
                              toast(context, res.message, error: !res.ok);
                              if (res.ok) {
                                _amountCtrl.clear();
                                _noteCtrl.clear();
                                app.bump();
                              }
                            },
                      icon: const Icon(Icons.send_outlined),
                      label: const Text('إرسال طلب التوريد للموافقة', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // سجل طلبات التوريد السابقة
      const SectionHead(icon: '', title: 'سجل طلبات التوريد', sub: 'متابعة كافة طلبات التوريد بين المركز وفروعه'),
            const SizedBox(height: 8),

            if (reqs.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('لا توجد طلبات توريد سابقة', style: TextStyle(color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                  ),
                ),
              )
            else
              ...reqs.map((r) {
                final isPending = r.status == 'PENDING_APPROVAL';
                final isExecuted = r.status == 'EXECUTED';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: isExecuted
                                    ? A2Z.okSoftOf(context)
                                    : (isPending ? A2Z.warnSoftOf(context) : A2Z.badSoftOf(context)),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isExecuted ? Icons.check : (isPending ? Icons.hourglass_bottom : Icons.close),
                                color: isExecuted
                                    ? A2Z.okOf(context)
                                    : (isPending ? A2Z.warnOf(context) : A2Z.destructiveOf(context)),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${r.branchName ?? "الفرع"} ↳ إلى ${r.hqName ?? "المركز الرئيسي"}',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                                  ),
                                  Text(
                                    r.createdAt.length >= 16 ? r.createdAt.substring(0, 16) : r.createdAt,
                                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${Money.fmt(r.amount)} ر.ي',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                color: A2Z.primaryOf(context),
                              ),
                            ),
                          ],
                        ),
                        if (isPending) ...[
                          const Divider(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: A2Z.destructiveOf(context),
                                  side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.4)),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () async {
                                  final res = await app.repo.resolveSupplyRequest(requestId: r.id, approve: false, actorId: me.id);
                                  if (!context.mounted) return;
                                  toast(context, res.message);
                                  app.bump();
                                },
                                child: const Text('رفض'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: A2Z.okOf(context),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () async {
                                  final res = await app.repo.resolveSupplyRequest(requestId: r.id, approve: true, actorId: me.id);
                                  if (!context.mounted) return;
                                  toast(context, res.message);
                                  app.bump();
                                },
                child: const Text('موافقة وتنفيذ القيد '),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _buildStatTile(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: color)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

// ============================================================
// 3) تبويب سحب الأرباح للبنك الخارجي (Bank Payout Requests)
// ============================================================
class _PayoutsTab extends StatefulWidget {
  const _PayoutsTab();

  @override
  State<_PayoutsTab> createState() => _PayoutsTabState();
}

class _PayoutsTabState extends State<_PayoutsTab> {
  // إصلاح تدقيق الويب: future مخزن + حالة خطأ مرئية
  Future<List<dynamic>>? _load;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final app = context.read<AppState>();
    final me = app.me!;
    _load = Future.wait([
      app.repo.myStores(me.id),
      app.repo.storePayoutRequests(merchantUserId: me.id),
      app.repo.pockets(me.id),
    ]);
  }

  final TextEditingController _bankCtrl = TextEditingController(text: 'بنك الكريمي للتمويل الأصغر الإسلامي');
  final TextEditingController _ibanCtrl = TextEditingController(text: 'YE05KURM0000000012345678');
  final TextEditingController _amountCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _bankCtrl.dispose();
    _ibanCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return FutureBuilder<List<dynamic>>(
      future: _load,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(error: '${snap.error}', onRetry: () => setState(_reload));
        }
        if (!snap.hasData) return const LoadingView();
        final stores = snap.data![0] as List<Store>;
        final payouts = snap.data![1] as List<StorePayoutRequest>;
        final pockets = snap.data![2] as List<Pocket>;
        final primaryStore = stores.isNotEmpty ? stores.first : null;
        final mainPocket = pockets.isNotEmpty ? pockets.first : null;
        final availableBal = mainPocket?.balance ?? 0;

        if (primaryStore == null) {
     return const Center(child: EmptyState(icon: '', title: 'لا يوجد متجر مرتبط بحسابك'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // بطاقة الرصيد المتاح للسحب
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(color: Color(0x331976D2), blurRadius: 14, offset: Offset(0, 6)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('الرصيد المتاح للسحب البنكي', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
                      Icon(Icons.account_balance, color: Colors.white70, size: 22),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${Money.fmt(availableBal)} ر.ي',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 26),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'المتجر: ${primaryStore.name} • سحب الأرباح بضمان أمانة المنصة المودعة بالبنك',
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // نموذج طلب السحب البنكي
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('طلب سحب أرباح لحساب بنكي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text('يتم حجز المبلغ مؤقتاً في الأمانات حتى اعتماد التحويل من البنك الخارجي', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 14),

                    TextField(
                      controller: _bankCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم البنك المستلم',
                        prefixIcon: Icon(Icons.account_balance, color: A2Z.primary),
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: _ibanCtrl,
                      decoration: const InputDecoration(
                        labelText: 'رقم الحساب أو الآيبان (IBAN)',
                        prefixIcon: Icon(Icons.credit_card, color: A2Z.primary),
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ المطلوب سحبه',
                        suffixText: 'ر.ي',
                        prefixIcon: const Icon(Icons.monetization_on_outlined, color: A2Z.primary),
                        helperText: 'الحد الأقصى: ${Money.fmt(availableBal)} ر.ي',
                      ),
                    ),
                    const SizedBox(height: 16),

                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _busy
                          ? null
                          : () async {
                              final amt = Money.parse(_amountCtrl.text);
                              if (amt <= 0) {
                                toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                                return;
                              }
                              if (amt > availableBal) {
                                toast(context, 'المبلغ المطلوب أكبر من رصيد المتجر المتاح', error: true);
                                return;
                              }
                              setState(() => _busy = true);
                              final res = await app.orders.requestStorePayout(
                                merchantId: me.id,
                                storeId: primaryStore.id,
                                amountMinor: amt,
                                bankName: _bankCtrl.text.trim(),
                                iban: _ibanCtrl.text.trim(),
                              );
                              setState(() => _busy = false);
                              if (!context.mounted) return;
                              toast(context, res.message, error: !res.ok);
                              if (res.ok) {
                                _amountCtrl.clear();
                                app.bump();
                              }
                            },
                      icon: const Icon(Icons.send),
                      label: const Text('إرسال طلب السحب للإدارة المالية', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // طلبات السحب السابقة
      const SectionHead(icon: '', title: 'سجل طلبات السحب البنكي', sub: 'حالة المطالبات والتحويلات لحسابك'),
            const SizedBox(height: 8),

            if (payouts.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('لا توجد طلبات سحب أرباح بعد', style: TextStyle(color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                  ),
                ),
              )
            else
              ...payouts.map((p) {
                final isApproved = p.status == 'APPROVED';
                final isPending = p.status == 'PENDING';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isApproved
                            ? A2Z.okSoftOf(context)
                            : (isPending ? A2Z.warnSoftOf(context) : A2Z.badSoftOf(context)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        isApproved ? Icons.verified : (isPending ? Icons.pending_actions : Icons.block),
                        color: isApproved
                            ? A2Z.okOf(context)
                            : (isPending ? A2Z.warnOf(context) : A2Z.destructiveOf(context)),
                        size: 22,
                      ),
                    ),
                    title: Text(
                      'سحب ${Money.fmt(p.amount)} ر.ي',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    subtitle: Text('${p.bankName}\n${p.accountIban}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                    isThreeLine: true,
                    trailing: StatusChip(
                      // دورة 21 (مواصفة التوحيد #4): إيموجيات ✅/⏳/❌ محذوفة من النص
                      isApproved ? 'تم الصرف' : (isPending ? 'قيد التدقيق' : 'مرفوض'),
                      tone: isApproved ? 'ok' : (isPending ? 'warn' : 'bad'),
                      small: true,
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
