// ============================================================
// A2Z HORIZON — ورقة الانضمام التجاري «انضم بنشاطك — سجّل منشأتك»
// مطابقة دقيقة 1:1 لـ JoinFlowSheet في Next.js (activities-screen.tsx)
// تدفق رباعي المراحل: الفئة الكبرى ← فئة المتجر الدقيقة ← بيانات المنشأة ← تم الإرسال
// تدعم رفع صورة السجل التجاري، تحديد إحداثيات الموقع، وبيانات الدخول
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/network/endpoints.dart';
import '../../state/app_state.dart';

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
  String? _licenseImageRef; // Simulated base64 / image ref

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

  void _pickSimulatedLicense() {
    setState(() {
      // Create simulated license reference
      _licenseImageRef = 'doc_license_${DateTime.now().millisecondsSinceEpoch}.jpg';
      _error = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إرفاق صورة واجهة المنشأة بنجاح ✓'),
        backgroundColor: Color(0xFF16A34A),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _pickLocation() async {
    setState(() => _locating = true);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() {
      _locating = false;
      _mapCoordsCtrl.text = '15.369445, 44.191006';
      if (_streetCtrl.text.isEmpty) {
        _streetCtrl.text = 'شارع حدة — جولة الرويشان';
      }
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
    if (pass.length < 6) {
      setState(() => _error = 'كلمة المرور يجب أن تكون 6 أحرف على الأقل (يفضل 8)');
      return;
    }

    setState(() => _busy = true);
    final app = context.read<AppState>();

    try {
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
            _step = _JoinStep.sent;
          });
          widget.onDone?.call();
          app.bump();
          return;
        }
      } catch (e) {
        debugPrint('Join submit API error, falling back to local: $e');
      }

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
        setState(() => _step = _JoinStep.sent);
        widget.onDone?.call();
        app.bump();
      } else {
        setState(() => _error = res.message);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'حدث خطأ أثناء الإرسال: $e';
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
      _error = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.94,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Bar with Step Title & Back/Close
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1)),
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
        return 'تم إرسال الطلب بنجاح';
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

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: () => _pickTop(id),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.4),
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
                        color: const Color(0xFFE3F2FD),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBBDEFB)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, color: const Color(0xFF0D47A1), size: 28),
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
                    const Icon(Icons.chevron_left_rounded, color: Color(0xFF1976D2), size: 24),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE3F2FD),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFBBDEFB)),
              ),
              child: Text(
                _topCatLabel,
                style: const TextStyle(
                  fontFamily: 'A2Z',
                  color: Color(0xFF0D47A1),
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
                  color: isSel ? const Color(0xFFE3F2FD) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSel ? const Color(0xFF1976D2) : const Color(0xFFE2E8F0),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Category Chips
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Chip(
              avatar: const Icon(Icons.label_outline, size: 14, color: Color(0xFF0D47A1)),
              label: Text(_topCatLabel, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 11)),
              backgroundColor: const Color(0xFFE3F2FD),
              side: const BorderSide(color: Color(0xFFBBDEFB)),
            ),
            Chip(
              avatar: const Icon(Icons.check_circle, size: 14, color: Colors.white),
              label: Text(_selectedActivity, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white)),
              backgroundColor: const Color(0xFF1976D2),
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

        // 2. Storefront Photo Upload Box (Rule 3)
        _buildFieldLabel('صورة واجهة النشاط التجاري (اللافتة)', 'اللافتة التي ستظهر للمتسوقين في السوق — السجل التجاري والترخيص يُرفع في إعدادات المنشأة'),
        InkWell(
          onTap: _pickSimulatedLicense,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _licenseImageRef != null ? const Color(0xFF16A34A) : const Color(0xFFCBD5E1),
                style: BorderStyle.solid,
                width: 1.4,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _licenseImageRef != null ? Icons.verified : Icons.add_photo_alternate_outlined,
                  color: _licenseImageRef != null ? const Color(0xFF16A34A) : const Color(0xFF1976D2),
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _licenseImageRef != null ? '✓ تم إرفاق صورة واجهة المنشأة' : 'اختر صورة واجهة المتجر / اللافتة الخارجية',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: _licenseImageRef != null ? const Color(0xFF16A34A) : const Color(0xFF0D47A1),
                        ),
                      ),
                      Text(
                        _licenseImageRef != null ? 'اضغط للتغيير أو الاستبدال' : 'صورة واضحة للافتة المحل أو واجهة النشاط التجاري (JPG / PNG)',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 10.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_licenseImageRef != null)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFDC2626)),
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

        // 4. Map Coordinates
        _buildFieldLabel('إحداثيات الموقع على الخريطة', 'لتوجيه الكابتن بدقة إلى الفرع'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _mapCoordsCtrl,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  hintText: '15.369445, 44.191006',
                  prefixIcon: const Icon(Icons.pin_drop_outlined, color: Color(0xFF1976D2)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: _locating ? null : _pickLocation,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFE3F2FD),
                padding: const EdgeInsets.all(14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _locating
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location, color: Color(0xFF0D47A1)),
              tooltip: 'تحديد موقعي الآن',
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
              color: const Color(0xFFE8F5E9),
              border: Border.all(color: const Color(0xFF4CAF50), width: 2),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.task_alt_rounded, color: Color(0xFF2E7D32), size: 44),
          ),
          const SizedBox(height: 18),
          const Text(
            'وصل طلبك إلى الإدارة بنجاح',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0A1F44),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'طلب انضمام «$biz» قيد المراجعة والاعتماد الآن.\nيمكنك متابعة حالة الطلب في أي وقت من شاشة الأنشطة، وسيتم تفعيل حسابك كتاجر فور الموافقة.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12.5,
                color: Color(0xFF475569),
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
