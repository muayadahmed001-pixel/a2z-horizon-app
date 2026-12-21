// ============================================================
// A2Z HORIZON — ورقة الانضمام التجاري «انضم بنشاطك — سجّل منشأتك»
// مطابقة دقيقة 1:1 لـ JoinFlowSheet في Next.js (activities-screen.tsx)
// تدفق رباعي المراحل: الفئة الكبرى ← فئة المتجر الدقيقة ← بيانات المنشأة ← تم الإرسال
// تدعم رفع صورة السجل التجاري، تحديد إحداثيات الموقع، وبيانات الدخول
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/endpoints.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import 'geo_qr_views.dart';

class JoinFlowSheet extends StatefulWidget {
  final VoidCallback? onDone;

  const JoinFlowSheet({super.key, this.onDone});

  static Future<void> show(BuildContext context, {VoidCallback? onDone}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => JoinFlowSheet(onDone: onDone),
    );
  }

  @override
  State<JoinFlowSheet> createState() => _JoinFlowSheetState();
}

enum _JoinStep { top, activity, form, sent }

class _JoinFlowSheetState extends State<JoinFlowSheet> {
  _JoinStep _step = _JoinStep.top;
  String? _selectedTopCat;
  String _selectedActivity = '';
  /// REQ العميل 30/11: لا يمكن فتح حساب تاجر قبل توثيق الحساب الشخصي — بوابة إلزامية
  bool _kycBlocked = false;

  // Form controllers
  final _bizNameCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'صنعاء');
  final _streetCtrl = TextEditingController();
  final _mapCoordsCtrl = TextEditingController();
  final _applicantNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _showPassword = false;
  bool _locating = false;
  bool _busy = false;
  String _error = '';
  String? _licenseImageRef; // مرجع الصورة المطلوبة — الرفع الفعلي يتم لاحقاً من الإدارة
  bool _savedLocally = false; // true عندما يُحفظ الطلب على الجهاز لانقطاع الاتصال

  // Top Categories
  static const _topCats = [
    {
      'id': 'SHOPS',
      'label': 'محلات ومنتجات',
      'icon': Icons.storefront_rounded,
      'sub': 'مطعم • بقالة • سوبرماركت • صيدلية • محطة وقود',
    },
    {
      'id': 'SUPPLIERS',
      'label': 'موردين وأعمال',
      'icon': Icons.precision_manufacturing_rounded,
      'sub': 'توريد • مقاولات • خدمات أعمال • نقل ولوجستيات',
    },
    {
      'id': 'CONSULTING',
      'label': 'استشارات قانونية ومهنية',
      'icon': Icons.balance_rounded,
      'sub': 'محاماة • استشارات • توثيق ومصادقات • محاسبة وضرائب',
    },
  ];

  // Specific Activities
  static const _shopActivities = [
    {'id': 'مطعم', 'icon': Icons.restaurant_rounded, 'sub': 'ولائم • وجبات • مشاوي'},
    {'id': 'بقالة', 'icon': Icons.shopping_basket_rounded, 'sub': 'بقالة يومية • ألبان • مواد تموينية'},
    {'id': 'سوبرماركت', 'icon': Icons.store_mall_directory_rounded, 'sub': 'تسوق شامل وتجزئة وجملة'},
    {'id': 'صيدلية', 'icon': Icons.local_pharmacy_rounded, 'sub': 'أدوية • مستحضرات • عناية صحية'},
    {'id': 'منتجات منزلية', 'icon': Icons.cleaning_services_rounded, 'sub': 'أواني • منظفات • تجهيزات منزل'},
    {'id': 'مركز متنوع', 'icon': Icons.category_rounded, 'sub': 'متجر شامل متعدد الأقسام'},
    {'id': 'محطة وقود', 'icon': Icons.local_gas_station_rounded, 'sub': 'بنزين • ديزل • زيوت ومحروقات'},
    {'id': 'أخرى', 'icon': Icons.more_horiz_rounded, 'sub': 'نشاط تجاري آخر من اختيارك'},
  ];

  static const _supplierActivities = [
    {'id': 'مورد جملة', 'icon': Icons.inventory_2_rounded, 'sub': 'توريد بضائع للمحلات والمطاعم'},
    {'id': 'مقاولات وتشطيب', 'icon': Icons.construction_rounded, 'sub': 'بناء • تشطيب • صيانة وترميم'},
    {'id': 'خدمات أعمال', 'icon': Icons.business_center_rounded, 'sub': 'تسويق • محاسبة • إدارة لوجستية'},
    {'id': 'نقل ولوجستيات', 'icon': Icons.local_shipping_rounded, 'sub': 'شحن • توصيل ثقيل • تخزين وتوزيع'},
  ];

  static const _consultingActivities = [
    {'id': 'استشارات قانونية', 'icon': Icons.gavel_rounded, 'sub': 'عقود • نزاعات تجارية • مرافعات'},
    {'id': 'توثيق ومصادقات', 'icon': Icons.history_edu_rounded, 'sub': 'توثيق رسمي • تصديق عقود ووكالات'},
    {'id': 'محاسبة وضرائب', 'icon': Icons.calculate_rounded, 'sub': 'دفاتر محاسبية • تقارير مالية • زكاة'},
  ];

  List<Map<String, dynamic>> get _currentActivities {
    switch (_selectedTopCat) {
      case 'SUPPLIERS':
        return _supplierActivities;
      case 'CONSULTING':
        return _consultingActivities;
      default:
        return _shopActivities;
    }
  }

  String get _topCatLabel {
    switch (_selectedTopCat) {
      case 'SUPPLIERS':
        return 'موردين وأعمال';
      case 'CONSULTING':
        return 'استشارات قانونية';
      default:
        return 'محلات ومنتجات';
    }
  }

  String get _bizNamePlaceholder {
    switch (_selectedTopCat) {
      case 'CONSULTING':
        return 'مثال: مكتب النخبة للتوثيق والاستشارات';
      case 'SUPPLIERS':
        return 'مثال: مؤسسة البناء والتعمير الحديثة';
      default:
        return 'مثال: مطعم وسوبرماركت الأصالة';
    }
  }

  @override
  void initState() {
    super.initState();
    _checkKycGate();
    final me = context.read<AppState>().me;
    if (me != null) {
      _applicantNameCtrl.text = me.name;
      _phoneCtrl.text = me.phone;
      _usernameCtrl.text = me.username;
    }
  }

  @override
  void dispose() {
    _bizNameCtrl.dispose();
    _cityCtrl.dispose();
    _streetCtrl.dispose();
    _mapCoordsCtrl.dispose();
    _applicantNameCtrl.dispose();
    _phoneCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _pickTop(String id) {
    setState(() {
      _selectedTopCat = id;
      _selectedActivity = '';
      _step = _JoinStep.activity;
      _error = '';
    });
  }

  void _pickActivity(String actId) {
    setState(() {
      _selectedActivity = actId;
      _step = _JoinStep.form;
      _error = '';
    });
  }

  void _registerLicenseRef() {
    setState(() {
      // نسجّل مرجع الصورة فقط — لا يوجد رفع فعلي في هذه الشاشة
      _licenseImageRef = 'pending_upload_license_${DateTime.now().millisecondsSinceEpoch}.jpg';
      _error = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('سيُطلب رفع الصورة لاحقاً من الإدارة'),
        backgroundColor: Color(0xFF0D47A1), // v16.42: أزرق الهوية العميق كصنوجات الملف نفسها بدل كهرمان B45309
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _pickLocation() {
    // تحديد الموقع الحقيقي عبر منتقي الخريطة — كان الزر يكتب إحداثيات ثابتة بعد مهلة وهمية
    double? lat;
    double? lng;
    final parts = _mapCoordsCtrl.text.trim().split(RegExp(r'[,\s]+'));
    if (parts.length >= 2) {
      lat = double.tryParse(parts[0]);
      lng = double.tryParse(parts[1]);
    }
    setState(() => _locating = true);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => A2ZMapPickerSheet(
        initialLat: lat ?? kYemenDefaultLat,
        initialLng: lng ?? kYemenDefaultLng,
        onConfirm: (loc) {
          if (!mounted) return;
          setState(() {
            _mapCoordsCtrl.text = '${loc.lat.toStringAsFixed(6)}, ${loc.lng.toStringAsFixed(6)}';
          });
        },
      ),
    ).whenComplete(() {
      if (mounted) setState(() => _locating = false);
    });
  }

  Future<void> _submit() async {
    setState(() => _error = '');

    final biz = _bizNameCtrl.text.trim();
    final city = _cityCtrl.text.trim();
    final street = _streetCtrl.text.trim();
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final applicant = _applicantNameCtrl.text.trim();
    final username = _usernameCtrl.text.trim();
    final pass = _passwordCtrl.text;

    if (biz.isEmpty) {
      setState(() => _error = 'أدخل اسم المنشأة التجارية');
      return;
    }
    if (_selectedActivity.isEmpty) {
      setState(() => _error = 'اختر نوع النشاط التجاري');
      return;
    }
    if (city.isEmpty || street.isEmpty) {
      setState(() => _error = 'أكمل بيانات العنوان: المدينة والشارع');
      return;
    }
    if (phone.length < 4) {
      setState(() => _error = 'أدخل رقم هاتف صحيح للتواصل');
      return;
    }
    if (applicant.isEmpty) {
      setState(() => _error = 'أدخل اسم صاحب المنشأة أو المفوض');
      return;
    }
    if (pass.length < 8) {
      setState(() => _error = 'كلمة المرور يجب أن تكون 8 أحرف على الأقل (متطلب الخادم)');
      return;
    }

    setState(() => _busy = true);
    final app = context.read<AppState>();

    try {
      // 1) الخادم أولاً — والسقوط للمحلي فقط عند انقطاع الاتصال (بلا statusCode)
      try {
        final apiRes = await ApiClient.instance.post(
          Endpoints.submitJoin,
          data: {
            'bizName': biz,
            'topCategory': _selectedTopCat ?? 'SHOPS',
            'activityType': _selectedActivity,
            'city': city,
            'street': street,
            'applicantName': applicant,
            'phone': phone,
            'username': username.isEmpty ? 'user_$phone' : username,
            'password': pass,
            'mapCoords': _mapCoordsCtrl.text.trim().isEmpty ? null : _mapCoordsCtrl.text.trim(),
            'licenseImageRef': _licenseImageRef,
          },
        );
        if (!mounted) return;
        if (apiRes['ok'] == true) {
          setState(() {
            _busy = false;
            _savedLocally = false;
            _step = _JoinStep.sent;
          });
          widget.onDone?.call();
          app.bump();
          return;
        }
      } on ApiException catch (e) {
        if (e.statusCode != null) {
          // رفض صريح من الخادم (بيانات مكررة، تحقق…) — نعرض سببه ولا نحفظ محلياً
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = e.message;
          });
          return;
        }
        debugPrint('Join submit offline — falling back to local: ${e.message}');
      }

      // 2) السقوط المحلي — انقطاع اتصال فقط
      final res = await app.repo.submitJoinRequest(
        userId: app.me?.id,
        applicantName: applicant,
        phone: phone,
        username: username.isEmpty ? 'user_$phone' : username,
        password: pass,
        bizName: biz,
        topCategory: _selectedTopCat ?? 'SHOPS',
        activityType: _selectedActivity,
        city: city,
        street: street,
        mapCoords: _mapCoordsCtrl.text.trim().isEmpty ? null : _mapCoordsCtrl.text.trim(),
        licenseImageRef: _licenseImageRef,
      );

      if (!mounted) return;
      setState(() => _busy = false);

      if (res.ok) {
        setState(() {
          _savedLocally = true;
          _step = _JoinStep.sent;
        });
        widget.onDone?.call();
        app.bump();
      } else {
        setState(() => _error = res.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر إرسال الطلب — تحقق من اتصالك وحاول مجدداً';
      });
    }
  }

  void _reset() {
    setState(() {
      _step = _JoinStep.top;
      _selectedTopCat = null;
      _selectedActivity = '';
      _bizNameCtrl.clear();
      _cityCtrl.text = 'صنعاء';
      _streetCtrl.clear();
      _mapCoordsCtrl.clear();
      _applicantNameCtrl.clear();
      _phoneCtrl.clear();
      _usernameCtrl.clear();
      _passwordCtrl.clear();
      _licenseImageRef = null;
      _savedLocally = false;
      _error = '';
    });
  }

  /// بوابة التوثيق: حساب شخصي موثق شرط لفتح حساب تاجر (بطاقة/جواز/رخصة + سيلفي)
  Future<void> _checkKycGate() async {
    final app = context.read<AppState>();
    final me = app.me;
    setState(() {
      _kycBlocked = me == null || me.kyc != 'VERIFIED';
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final cs = Theme.of(context).colorScheme;

    // ===== بوابة التوثيق (REQ العميل 30/11): لا حساب تاجر قبل توثيق الحساب الشخصي =====
    if (_kycBlocked) {
      return SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 30),
          decoration: BoxDecoration(color: A2Z.surfaceOf(context), borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: cs.outline, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 22),
              Center(
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFFECACA))),
                  child: const Icon(Icons.gpp_bad_rounded, color: Color(0xFFB91C1C), size: 38),
                ),
              ),
              const SizedBox(height: 16),
              const Center(child: Text('التوثيق مطلوب أولاً', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17))),
              const SizedBox(height: 10),
              const Text(
                'لا يمكن فتح حساب تاجر قبل توثيق حسابك الشخصي.\nالتوثيق ببطاقة شخصية أو جواز سفر أو رخصة سواقة + سيلفي للتحقق الحيوي — من الإعدادات ← توثيق الهوية.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.7, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                child: const Text('سأوثّق من الإعدادات ثم أعود', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.94,
      ),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Bar with Step Title & Back/Close
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cs.outline, width: 1)),
            ),
            child: Row(
              children: [
                if (_step != _JoinStep.top && _step != _JoinStep.sent)
                  IconButton(
                    icon: const Icon(Icons.arrow_forward, color: Color(0xFF0D47A1)),
                    tooltip: 'رجوع',
                    onPressed: () {
                      setState(() {
                        if (_step == _JoinStep.form) {
                          _step = _JoinStep.activity;
                        } else if (_step == _JoinStep.activity) {
                          _step = _JoinStep.top;
                        }
                      });
                    },
                  )
                else
                  const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _stepTitle,
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: Color(0xFF0A1F44),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _buildStepDot(0),
                          const SizedBox(width: 4),
                          _buildStepDot(1),
                          const SizedBox(width: 4),
                          _buildStepDot(2),
                          const SizedBox(width: 4),
                          _buildStepDot(3),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Scrollable Body
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFFCDD2)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Color(0xFFC62828), size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error,
                              style: const TextStyle(
                                fontFamily: 'A2Z',
                                color: Color(0xFFC62828),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // STEP 1: Top Category
                  if (_step == _JoinStep.top) _buildStepTopCategories(),

                  // STEP 2: Specific Activity
                  if (_step == _JoinStep.activity) _buildStepActivitiesGrid(),

                  // STEP 3: Form
                  if (_step == _JoinStep.form) _buildStepCommercialForm(),

                  // STEP 4: Confirmation / Sent
                  if (_step == _JoinStep.sent) _buildStepSuccessConfirmation(),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  Widget _buildStepDot(int index) {
    final curIndex = _step.index;
    final isDoneOrCurrent = index <= curIndex;
    final isCurrent = index == curIndex;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      height: 4,
      width: isCurrent ? 24 : 10,
      decoration: BoxDecoration(
        color: isDoneOrCurrent ? const Color(0xFF1976D2) : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }

  String get _stepTitle {
    switch (_step) {
      case _JoinStep.top:
        return 'انضم بنشاطك — اختر المجال';
      case _JoinStep.activity:
        return 'فئات $_topCatLabel';
      case _JoinStep.form:
        return 'بيانات المنشأة التجارية';
      case _JoinStep.sent:
        return _savedLocally ? 'تم حفظ الطلب على الجهاز' : 'تم إرسال الطلب بنجاح';
    }
  }

  // ============================================================
  // الخطوة 1: اختيار الفئة الكبرى
  // ============================================================
  Widget _buildStepTopCategories() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'اختر طبيعة نشاطك التجاري — كل فئة تفتح قائمة الأنشطة الدقيقة المناسبة لها ثم نموذج بيانات المنشأة.',
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 12.5,
            color: Color(0xFF64748B),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        ..._topCats.map((tc) {
          final id = tc['id'] as String;
          final label = tc['label'] as String;
          final icon = tc['icon'] as IconData;
          final sub = tc['sub'] as String;
          final cs = Theme.of(context).colorScheme;

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: () => _pickTop(id),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cs.outline, width: 1.4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, color: cs.onPrimaryContainer, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: Color(0xFF0A1F44),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            sub,
                            style: const TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Color(0xFF1976D2), size: 24),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  // ============================================================
  // الخطوة 2: شبكة فئات المتاجر والأنشطة الدقيقة
  // ============================================================
  Widget _buildStepActivitiesGrid() {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
              ),
              child: Text(
                _topCatLabel,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'اختر النشاط المناسب لمنشأتك بدقة:',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.35,
          ),
          itemCount: _currentActivities.length,
          itemBuilder: (ctx, i) {
            final act = _currentActivities[i];
            final id = act['id'] as String;
            final icon = act['icon'] as IconData;
            final sub = act['sub'] as String;
            final isSel = _selectedActivity == id;

            return InkWell(
              onTap: () => _pickActivity(id),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSel ? cs.primaryContainer : A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSel ? cs.primary : cs.outline,
                    width: isSel ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: isSel ? const Color(0xFF0D47A1) : const Color(0xFF1E88E5), size: 26),
                    const SizedBox(height: 6),
                    Text(
                      id,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: isSel ? const Color(0xFF0D47A1) : const Color(0xFF0A1F44),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      sub,
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 9.5,
                        color: Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ============================================================
  // الخطوة 3: بيانات المنشأة التجارية والاعتماد
  // ============================================================
  Widget _buildStepCommercialForm() {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Category Chips
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Chip(
              avatar: Icon(Icons.label_outline, size: 14, color: cs.onPrimaryContainer),
              label: Text(_topCatLabel, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 11)),
              backgroundColor: cs.primaryContainer,
              side: BorderSide(color: cs.primary.withValues(alpha: 0.30)),
            ),
            Chip(
              avatar: const Icon(Icons.check_circle, size: 14, color: Colors.white),
              label: Text(_selectedActivity, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white)),
              backgroundColor: cs.primary,
              side: BorderSide.none,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 1. Business Name
        _buildFieldLabel('اسم المنشأة التجارية *', 'الاسم الذي سيظهر للعملاء في السوق'),
        TextField(
          controller: _bizNameCtrl,
          decoration: InputDecoration(
            hintText: _bizNamePlaceholder,
            prefixIcon: const Icon(Icons.storefront, color: Color(0xFF1976D2)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
          ),
        ),
        const SizedBox(height: 12),

        // 2. Storefront Photo (لا يوجد رفع فعلي هنا — يُسجَّل الطلب وترفع الإدارة الصورة لاحقاً)
        _buildFieldLabel('صورة واجهة النشاط التجاري (اللافتة)', 'اللافتة التي ستظهر للمتسوقين في السوق — السجل التجاري والترخيص يُرفع في إعدادات المنشأة'),
        InkWell(
          onTap: _registerLicenseRef,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _licenseImageRef != null ? A2Z.okOf(context) : cs.outline,
                style: BorderStyle.solid,
                width: 1.4,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _licenseImageRef != null ? Icons.schedule_rounded : Icons.add_photo_alternate_outlined,
                  color: _licenseImageRef != null ? A2Z.warnOf(context) : cs.primary,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _licenseImageRef != null ? 'تم تسجيل طلب إرفاق الصورة — الرفع لاحقاً' : 'اختر صورة واجهة المتجر / اللافتة الخارجية',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: _licenseImageRef != null ? A2Z.warnOf(context) : A2Z.inkOf(context),
                        ),
                      ),
                      Text(
                        _licenseImageRef != null ? 'سيُطلب رفع الصورة لاحقاً من الإدارة' : 'صورة واضحة للافتة المحل أو واجهة النشاط التجاري (JPG / PNG)',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 10.5,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_licenseImageRef != null)
                  IconButton(
                    tooltip: 'إزالة',
                    icon: Icon(Icons.delete_outline, color: A2Z.destructiveOf(context)),
                    onPressed: () => setState(() => _licenseImageRef = null),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 3. City & Street
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFieldLabel('المدينة / القرية *', null),
                  TextField(
                    controller: _cityCtrl,
                    decoration: InputDecoration(
                      hintText: 'مثال: صنعاء',
                      prefixIcon: const Icon(Icons.location_city, color: Color(0xFF1976D2)),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFieldLabel('الشارع / الزقة *', null),
                  TextField(
                    controller: _streetCtrl,
                    decoration: InputDecoration(
                      hintText: 'مثال: شارع حدة',
                      prefixIcon: const Icon(Icons.signpost_outlined, color: Color(0xFF1976D2)),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 4. Map Coordinates — تُحدَّد من منتقي الخريطة (لا إحداثيات مفترضة)
        _buildFieldLabel('إحداثيات الموقع على الخريطة', 'لتوجيه الكابتن بدقة إلى الفرع — اضغط زر الموقع لتحديده من الخريطة'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _mapCoordsCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: InputDecoration(
                  hintText: 'خط العرض, الطول الجغرافي',
                  prefixIcon: Icon(Icons.pin_drop_outlined, color: cs.primary),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: _locating ? null : _pickLocation,
              style: IconButton.styleFrom(
                backgroundColor: cs.primaryContainer,
                foregroundColor: cs.onPrimaryContainer,
                padding: const EdgeInsets.all(14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _locating
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              tooltip: 'تحديد الموقع من الخريطة',
            ),
          ],
        ),

        const SizedBox(height: 16),
        const Divider(color: Color(0xFFE2E8F0)),
        const SizedBox(height: 10),

        // 5. Login Credentials
        Row(
          children: const [
            Icon(Icons.vpn_key_outlined, size: 16, color: Color(0xFF0D47A1)),
            SizedBox(width: 6),
            Text(
              'بيانات الدخول — لفتح متجرك بعد الاعتماد',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w900,
                fontSize: 13,
                color: Color(0xFF0A1F44),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        _buildFieldLabel('اسم صاحب المنشأة أو المفوض *', null),
        TextField(
          controller: _applicantNameCtrl,
          decoration: InputDecoration(
            hintText: 'الاسم الثلاثي أو الرباعي',
            prefixIcon: const Icon(Icons.person_outline, color: Color(0xFF1976D2)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 10),

        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFieldLabel('رقم الهاتف *', 'للتواصل والدخول'),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      hintText: '770000002',
                      prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF1976D2)),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFieldLabel('اسم المستخدم', '3-20 حرف'),
                  TextField(
                    controller: _usernameCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      hintText: 'store_owner',
                      prefixIcon: const Icon(Icons.alternate_email, color: Color(0xFF1976D2)),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        _buildFieldLabel('كلمة المرور *', '8 أحرف على الأقل'),
        TextField(
          controller: _passwordCtrl,
          obscureText: !_showPassword,
          decoration: InputDecoration(
            hintText: '••••••••',
            prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF1976D2)),
            suffixIcon: IconButton(
              icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, color: const Color(0xFF64748B)),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 20),

        // Submit Button
        FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF0D47A1),
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text(
                  'إرسال طلب الانضمام للتحقق',
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15),
                ),
        ),
        const SizedBox(height: 8),

        const Text(
          'تراجع الإدارة بيانات السجل ثم يُنشأ متجرك كاملاً — الحساب والفروع والقائمة — ويصلك تنبيه فوري بالاعتماد.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'A2Z',
            fontSize: 10.5,
            color: Color(0xFF64748B),
            height: 1.45,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // الخطوة 4: شاشة التأكيد والنجاح (تم الإرسال للإدارة)
  // ============================================================
  Widget _buildStepSuccessConfirmation() {
    final biz = _bizNameCtrl.text.trim();
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _savedLocally ? A2Z.warnSoftOf(context) : A2Z.okSoftOf(context),
              border: Border.all(color: _savedLocally ? A2Z.warnOf(context) : A2Z.okOf(context), width: 2),
            ),
            alignment: Alignment.center,
            child: Icon(
              _savedLocally ? Icons.phonelink_lock_rounded : Icons.task_alt_rounded,
              color: _savedLocally ? A2Z.warnOf(context) : A2Z.okOf(context),
              size: 44,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _savedLocally ? 'حُفظ طلبك على الجهاز (محلياً — سيُرسل عند الاتصال)' : 'وصل طلبك إلى الإدارة بنجاح',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _savedLocally
                  ? 'طلب انضمام «$biz» محفوظ على هذا الجهاز لأن الخادم غير متاح الآن — سيُرسل إلى الإدارة عند عودة الاتصال.\nيمكنك متابعة حالة الطلب في أي وقت من شاشة الأنشطة.'
                  : 'طلب انضمام «$biz» قيد المراجعة والاعتماد الآن.\nيمكنك متابعة حالة الطلب في أي وقت من شاشة الأنشطة، وسيتم تفعيل حسابك كتاجر فور الموافقة.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12.5,
                color: A2Z.inkSoftOf(context),
                height: 1.55,
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                _reset();
                Navigator.pop(context);
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                'تمام — فهمت',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label, String? hint) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w800,
              fontSize: 12,
              color: Color(0xFF0A1F44),
            ),
          ),
          if (hint != null)
            Text(
              hint,
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 10,
                color: Color(0xFF64748B),
              ),
            ),
        ],
      ),
    );
  }
}
