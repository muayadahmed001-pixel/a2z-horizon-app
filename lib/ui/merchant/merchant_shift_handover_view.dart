import '../../core/theme.dart';
// ============================================================
// A2Z HORIZON — شاشة وردية اليوم وجرد النقدية وتسليم العهدة
// مطابقة دقيقة 1:1 لـ ShiftView في Next.js (pos-portal.tsx & merchant-portal.tsx)
// إدارة عهدة الدرج + كشف المبيعات الرقمية والنقدية + إغلاق الوردية Z-Report
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantShiftHandoverView extends StatefulWidget {
  final VoidCallback? onBack;

  const MerchantShiftHandoverView({super.key, this.onBack});

  @override
  State<MerchantShiftHandoverView> createState() => _MerchantShiftHandoverViewState();
}

class _MerchantShiftHandoverViewState extends State<MerchantShiftHandoverView> {
  String _filter = 'all'; // all, digital, cash
  bool _isLoading = true;
  String _error = ''; // دورة 23: الفشل الصامت كان يعرض شاشة فارغة بلا تفسير — الآن بطاقة خطأ مع إعادة المحاولة
  PosShift? _currentShift;
  List<CashierSale> _sales = [];
  int _digitalTotal = 0;
  int _cashTotal = 0;
  int _cashPending = 0;
  DateTime _lastSync = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    try {
      // جلب الوردية النشطة
      final shift = await app.orders.posCurrentShift(me.id);

      // جلب مبيعات اليوم
      final sales = await app.repo.sales(cashierId: me.id);

      int dig = 0;
      int csh = 0;
      for (final s in sales) {
        if (s.saleType == 'DIGITAL') {
          dig += s.amount;
        } else {
          csh += s.amount;
        }
      }

      // حساب النقد المعلق بالدرج
      final pending = sales.where((s) => s.saleType == 'CASH').fold<int>(0, (a, s) => a + s.amount);

      if (mounted) {
        setState(() {
          _currentShift = shift;
          _sales = sales;
          _digitalTotal = dig;
          _cashTotal = csh;
          _cashPending = pending;
          _lastSync = DateTime.now();
          _error = '';
          _isLoading = false;
        });
      }
    } catch (e) {
      // دورة 23: كان الفشل يُبتلع بصمت (شاشة فارغة بلا وردية ولا مبيعات بلا تفسير)
      // — الآن حالة خطأ تُعرض ببطاقة إعادة المحاولة المعتمدة في كل أسطح التاجر.
      if (mounted) {
        setState(() {
          _error = '$e';
          _isLoading = false;
        });
      }
    }
  }

  List<CashierSale> get _filteredSales {
    switch (_filter) {
      case 'digital':
        return _sales.where((s) => s.saleType == 'DIGITAL').toList();
      case 'cash':
        return _sales.where((s) => s.saleType == 'CASH').toList();
      case 'pending':
        return _sales.where((s) => s.saleType == 'CASH').toList();
      default:
        return _sales;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('وردية اليوم وجرد النقدية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          // v15.4.2: وراثة الثيم المركزي — كانت بيضاء صلبة تنفجر في الوضع الليلي
          elevation: 0.5,
          leading: widget.onBack != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                  onPressed: widget.onBack,
                )
              : null,
          actions: [
            // مؤشر حالة المزامنة اللحظية
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: A2Z.okOf(context), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'يقظ ${_lastSync.hour.toString().padLeft(2, '0')}:${_lastSync.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: A2Z.okOf(context)),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث البيانات',
              onPressed: _loadData,
            ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            // دورة 23: فشل التحميل يعرض بطاقة الخطأ المعتمدة (أيقونة + رسالة + زر إعادة
            // المحاولة يستدعي نفس دالة التحميل) بدل الشاشة الفارغة الصامتة.
            : _error.isNotEmpty
                ? ErrorRetryCard(
                    label: 'تعذر تحميل بيانات الوردية والمبيعات',
                    error: _error,
                    onRetry: _loadData,
                  )
                : RefreshIndicator(
                onRefresh: _loadData,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  children: [
                    // بطاقة الوردية الحالية والإجراءات
                    _buildShiftStatusCard(),

                    const SizedBox(height: 14),

                    // شبكة الإحصائيات المالية الثلاثية
                    _buildFinancialStatsGrid(),

                    // بانر النقد المعلق في الدرج
                    if (_cashPending > 0) ...[
                      const SizedBox(height: 12),
                      _buildDrawerCashPendingBanner(),
                    ],

                    const SizedBox(height: 18),

                    // فلاتر العمليات — دورة 23 (مواصفة التوحيد #2)
                    _buildFilterDropdown(),

                    const SizedBox(height: 12),

                    // قائمة سجل العمليات
                    _buildSalesSection(),
                  ],
                ),
              ),
      ),
    );
  }

  // بطاقة حالة الوردية (مفتوحة / مغلقة)
  Widget _buildShiftStatusCard() {
    final hasOpen = _currentShift != null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: hasOpen
              ? [A2Z.gradC, A2Z.primary]
              : [const Color(0xFF37474F), const Color(0xFF263238)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: A2ZShadow.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  hasOpen ? Icons.timelapse_rounded : Icons.lock_clock_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasOpen ? 'وردية نشطة قيد التشغيل' : 'لا توجد وردية مفتوحة حالياً',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                      hasOpen
                          ? 'فُتحت: ${_formatIsoTime(_currentShift!.openedAt)}'
                          : 'افتح وردية جديدة لبدء تسجيل مبيعات الكاشير والدرج',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: hasOpen ? A2Z.okOf(context) : A2Z.warnOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  hasOpen ? 'مفتوحة' : 'مغلقة',
                  style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          if (hasOpen) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _miniColumn('عهدة الافتتاح', formatMoney(_currentShift!.openingFloat, 'YER')),
                  Container(width: 1, height: 30, color: Colors.white24),
                  _miniColumn('نقدية المبيعات', formatMoney(_cashTotal, 'YER')),
                  Container(width: 1, height: 30, color: Colors.white24),
                  _miniColumn('المتوقع بالدرج', formatMoney(_currentShift!.openingFloat + _cashTotal, 'YER')),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    // v16.29.1 (QA): ألوان من الثيم (الوضع الليلي)
                    style: ElevatedButton.styleFrom(
                      backgroundColor: A2Z.surfaceOf(context),
                      foregroundColor: A2Z.primaryOf(context),
                      minimumSize: const Size.fromHeight(44),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _showShiftCloseoutModal,
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('إغلاق الوردية وجرد النقدية (Z-Report)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: A2Z.okOf(context),
                foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _showOpenShiftModal,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
       label: const Text('فتح وردية جديدة بعهدة نقدية ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniColumn(String title, String value) {
    return Column(
      children: [
        Text(title, style: const TextStyle(color: Colors.white70, fontSize: 10)),
        const SizedBox(height: 3),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'A2Z')),
      ],
    );
  }

  // شبكة الإحصائيات الثلاثية
  Widget _buildFinancialStatsGrid() {
    return Row(
      children: [
        Expanded(
          child: _statCard(
            label: 'مبيعات رقمية',
            amount: formatMoney(_digitalTotal, 'YER'),
            icon: Icons.credit_card_rounded,
            color: A2Z.primaryOf(context),
            bgColor: A2Z.infoSoftOf(context),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            label: 'نقدية اليوم',
            amount: formatMoney(_cashTotal, 'YER'),
            icon: Icons.payments_rounded,
            color: A2Z.primaryOf(context),
            bgColor: A2Z.primaryOf(context).withValues(alpha: 0.10),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            label: 'غير مودع بالدرج',
            amount: formatMoney(_cashPending, 'YER'),
            icon: _cashPending > 0 ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
            color: _cashPending > 0 ? A2Z.destructiveOf(context) : A2Z.okOf(context),
            bgColor: _cashPending > 0 ? A2Z.badSoftOf(context) : A2Z.okSoftOf(context),
          ),
        ),
      ],
    );
  }

  Widget _statCard({
    required String label,
    required String amount,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount,
              style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600, fontFamily: 'A2Z'),
            ),
          ),
        ],
      ),
    );
  }

  // بانر النقدية غير المودعة
  Widget _buildDrawerCashPendingBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.warnSoftOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet_rounded, color: A2Z.warnOf(context), size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('يوجد نقد بالدرج لم يُودع بعد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: A2Z.inkOf(context))),
                Text(
                  'المبلغ ${formatMoney(_cashPending, 'YER')} بحاجة للإيداع لتسجيل قيد بنكي رسمي.',
                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: A2Z.warnOf(context),
              foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            onPressed: _showBankDepositDialog,
            child: const Text('إيداع الآن'),
          ),
        ],
      ),
    );
  }

  // فلاتر العمليات — دورة 23 (مواصفة التوحيد #2): كانت شرائح أفقياً قابلة للتمرير والقص
  // على الشاشة الضيقة — صارت قائمة منسدلة واحدة بعدادات حية بنفس نمط فلاتر الطلبات
  // (دورة 21) والفواتير وسجل الحركات (دورة 20) وتصنيفات الكميات (دورة 22).
  Widget _buildFilterDropdown() {
    final digitalCount = _sales.where((s) => s.saleType == 'DIGITAL').length;
    final cashCount = _sales.where((s) => s.saleType == 'CASH').length;
    return DropdownButtonFormField<String>(
      key: ValueKey('shift-filter-$_filter'),
      initialValue: _filter,
      isExpanded: true,
      borderRadius: BorderRadius.circular(14),
      decoration: InputDecoration(
        labelText: 'تصفية العمليات',
        prefixIcon: const Icon(Icons.filter_list_rounded),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      items: [
        DropdownMenuItem(value: 'all', child: _filterOption(Icons.list_alt_rounded, 'الكل', _sales.length)),
        DropdownMenuItem(value: 'digital', child: _filterOption(Icons.credit_card_rounded, 'رقمي', digitalCount)),
        DropdownMenuItem(value: 'cash', child: _filterOption(Icons.payments_rounded, 'نقدي', cashCount)),
      ],
      onChanged: (v) => setState(() => _filter = v ?? 'all'),
    );
  }

  /// صف خيار التصفية داخل القائمة المنسدلة: أيقونة + الاسم + العداد الحي (نمط دورة 21)
  Widget _filterOption(IconData icon, String label, int count) {
    return Row(
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 8),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Text('($count)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5)),
      ],
    );
  }

  // قائمة العمليات
  Widget _buildSalesSection() {
    final list = _filteredSales;
    if (list.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          children: [
            Icon(Icons.receipt_rounded, size: 48, color: A2Z.ink3Of(context)),
            const SizedBox(height: 10),
            Text('لا توجد مبيعات مسجلة في هذا التبويب', style: TextStyle(fontWeight: FontWeight.bold, color: A2Z.ink3Of(context))),
            const SizedBox(height: 4),
            Text('ستظهر العمليات الجديدة لحظة إتمامها من الكتالوج أو البيع السريع', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
          ],
        ),
      );
    }

    return Column(
      children: list.map((s) {
        final isDigital = s.saleType == 'DIGITAL';
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDigital ? A2Z.infoSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isDigital ? Icons.credit_card_rounded : Icons.payments_rounded,
                  color: isDigital ? A2Z.primaryOf(context) : A2Z.warnOf(context),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بيع ${isDigital ? 'رقمي' : 'نقدي'} #${s.code}',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: A2Z.inkOf(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatIsoTime(s.createdAt),
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatMoney(s.amount, 'YER'),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      fontFamily: 'A2Z',
                      color: isDigital ? A2Z.primaryOf(context) : A2Z.okOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDigital ? A2Z.infoSoftOf(context) : A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isDigital ? 'مقيد بالرصيد' : 'نقد بالدرج',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: isDigital ? A2Z.infoOf(context) : A2Z.warnOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // نافذة فتح وردية جديدة
  void _showOpenShiftModal() {
    final floatCtrl = TextEditingController(text: '0');
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.add_circle_outline_rounded, color: A2Z.primaryOf(context), size: 24),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('فتح وردية جديدة للكاشير', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const Divider(),
              const SizedBox(height: 10),
              Text(
                'أدخل مبلغ العهدة النقدية الابتدائية الموجودة حالياً في الدرج:',
                style: TextStyle(fontSize: 12, color: A2Z.inkOf(context)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: floatCtrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'عهدة الافتتاح (Opening Float)',
                  hintText: '0',
                  suffixText: 'YER',
                  prefixIcon: Icon(Icons.money_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.primaryOf(context),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final floatVal = int.tryParse(floatCtrl.text.replaceAll(',', '')) ?? 0;
                  final stores = await app.repo.myStoresOf(me.id);
                  final storeId = stores.firstOrNull?.id ?? 1;
                  final res = await app.orders.posOpenShift(
                    cashierId: me.id,
                    storeId: storeId,
                    openingFloat: floatVal,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(res.message),
                      backgroundColor: res.ok ? A2Z.ok : A2Z.destructive,
                    ),
                  );
                  _loadData();
                },
        child: const Text('تأكيد وبدء تشغيل الوردية ', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // نافذة إغلاق الوردية وجرد النقدية Z-Report وتسليم العهدة
  void _showShiftCloseoutModal() {
    final shift = _currentShift;
    if (shift == null) return;

    final expectedCash = shift.openingFloat + _cashTotal;
    final actualCtrl = TextEditingController(text: expectedCash.toString());
    final notesCtrl = TextEditingController();
    final staffCtrl = TextEditingController();
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final actualVal = int.tryParse(actualCtrl.text.replaceAll(',', '')) ?? 0;
          final diff = actualVal - expectedCash;

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.receipt_long_rounded, color: A2Z.primaryOf(context), size: 24),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('جرد النقدية وإغلاق الوردية (Z-Report)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 8),

                    // جدول المطابقة المحاسبية
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.infoSoftOf(context).withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        children: [
                          _rowLine('عهدة بداية الوردية', formatMoney(shift.openingFloat, 'YER')),
                          const Divider(height: 12),
                          _rowLine('مبيعات نقدية محصلة', formatMoney(_cashTotal, 'YER')),
                          const Divider(height: 12),
                          _rowLine('المبيعات الرقمية (مقيدة)', formatMoney(_digitalTotal, 'YER')),
                          const Divider(height: 12),
                          _rowLine('النقدية المفترضة بالدرج', formatMoney(expectedCash, 'YER'), isBold: true),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // إدخال الجرد الفعلي للنقد
                    TextField(
                      controller: actualCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setModalState(() {}),
                      // v16.46.5 (QA POS #3): القيمة كانت معبأة مسبقاً بالنقد المتوقع
                      // دون إعلان — الكاشير يكتب عدّه فيلتصق بالمبلغ القديم (50000
                      // تصبح 5120000). اللمس يظلل الكل فالكتابة تستبدل، والقيمة
                      // معلَنة نصاً في helper فتظهر في الواجهة وفي الدلالة.
                      onTap: () => actualCtrl.selection = TextSelection(baseOffset: 0, extentOffset: actualCtrl.text.length),
                      decoration: InputDecoration(
                        labelText: 'العد الفعلي للنقد الموجود بالدرج',
                        helperText: 'معبأ بالنقد المتوقع ${formatMoney(expectedCash, 'YER')} — اكتب عدّك الفعلي ليحل محله',
                        suffixText: 'YER',
                        prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
                        border: const OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // مؤشر المطابقة (مطابق / عجز / فائض)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: diff == 0
                            ? A2Z.okSoftOf(context)
                            : (diff > 0 ? A2Z.infoSoftOf(context) : A2Z.badSoftOf(context)),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: diff == 0
                              ? A2Z.okOf(context).withValues(alpha: 0.4)
                              : (diff > 0 ? A2Z.infoOf(context).withValues(alpha: 0.4) : A2Z.destructiveOf(context).withValues(alpha: 0.4)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            diff == 0
                                ? Icons.check_circle_outline
                                : (diff > 0 ? Icons.arrow_upward_rounded : Icons.warning_rounded),
                            color: diff == 0
                                ? A2Z.okOf(context)
                                : (diff > 0 ? A2Z.infoOf(context) : A2Z.destructiveOf(context)),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              diff == 0
                                  ? 'النقد الفعلي يطابق الحسابات تماماً (0 عجز)'
                                  : (diff > 0
                                      ? 'يوجد فائض في الدرج بمقدار: ${formatMoney(diff, 'YER')}'
                                      : 'يوجد عجز في الدرج بمقدار: ${formatMoney(diff.abs(), 'YER')}'),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: diff == 0
                                    ? A2Z.okOf(context)
                                    : (diff > 0 ? A2Z.infoOf(context) : A2Z.destructiveOf(context)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // تسليم المناوب
                    TextField(
                      controller: staffCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم الموظف / المشرف المستلم للعهدة',
                        hintText: 'مثال: الكاشير سالم أو المشرف الميداني',
                        prefixIcon: Icon(Icons.person_pin_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 10),

                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات ختامية للوردية (اختياري)',
                        prefixIcon: Icon(Icons.notes_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 18),

                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        final noteStr = [
                          if (staffCtrl.text.trim().isNotEmpty) 'تسليم للموظف: ${staffCtrl.text.trim()}',
                          if (notesCtrl.text.trim().isNotEmpty) notesCtrl.text.trim(),
                        ].join(' — ');

                        final res = await app.orders.posCloseShift(
                          cashierId: me.id,
                          shiftId: shift.id,
                          closingCash: actualVal,
                          notes: noteStr.isEmpty ? null : noteStr,
                        );

                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res.message),
                            backgroundColor: res.ok ? A2Z.ok : A2Z.destructive,
                          ),
                        );
                        _loadData();
                      },
                      icon: const Icon(Icons.lock_rounded, size: 18),
           label: const Text('إغلاق واعتماد التقرير المالي Z-Report ', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _rowLine(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: A2Z.inkOf(context))),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'A2Z', color: isBold ? A2Z.primaryOf(context) : A2Z.inkOf(context))),
      ],
    );
  }

  // نافذة إيداع النقد في بنك الأمانة
  void _showBankDepositDialog() {
    final amtCtrl = TextEditingController(text: _cashPending.toString());
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.account_balance_rounded, color: A2Z.okOf(context), size: 24),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('إيداع نقدية الدرج في بنك الأمانة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const Divider(),
              const SizedBox(height: 10),
              Text(
                'المبلغ المتاح للإيداع حالياً: ${formatMoney(_cashPending, 'YER')}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                'سيتم تسجيل قيد محاسبي مزدوج (مدين 1101 بنوك الأمانة / دائن 2101 أمانات التاجر).',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'المبلغ المودع',
                  suffixText: 'YER',
                  prefixIcon: Icon(Icons.payments_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.okOf(context),
                  foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final amt = int.tryParse(amtCtrl.text.replaceAll(',', '')) ?? 0;
                  if (amt <= 0 || amt > _cashPending) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('الرجاء إدخال مبلغ صحيح ضمن النقد المتاح بالدرج')),
                    );
                    return;
                  }
                  final stores = await app.repo.myStoresOf(me.id);
                  final storeId = stores.firstOrNull?.id ?? 1;
                  final res = await app.orders.cashDeposit(
                    cashierId: me.id,
                    storeId: storeId,
                    amount: amt,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(res.message),
                      backgroundColor: res.ok ? A2Z.ok : A2Z.destructive,
                    ),
                  );
                  _loadData();
                },
                child: const Text('تأكيد الإيداع في بنك الأمانة', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatIsoTime(String iso) {
    try {
      final dt = DateTime.parse(iso);
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m — ${dt.day}/${dt.month}';
    } catch (_) {
      return iso;
    }
  }
}
