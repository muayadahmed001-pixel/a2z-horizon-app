// ============================================================
// A2Z HORIZON — ورقة تسجيل مزودي الخدمة الذاتي «الغرف» (REQ العميل 29/11)
// أصحاب شبكات الواي فاي: يسجلون شبكاتهم بأنفسهم من نفس البوابة
// شركات التوصيل: تقدم طلب انضمام كغرفة تابعة للمنصة
// خادم أولاً + سقوط آمن للتخزين المحلي (نمط JoinFlowSheet الموحد)
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/endpoints.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class ProviderRegSheet extends StatefulWidget {
  /// WIFI_NETWORK — شبكة واي فاي محلية / DELIVERY_COMPANY — غرفة توصيل
  final String kind;
  final VoidCallback? onDone;

  const ProviderRegSheet({super.key, required this.kind, this.onDone});

  static Future<void> show(BuildContext context, {required String kind, VoidCallback? onDone}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ProviderRegSheet(kind: kind, onDone: onDone),
    );
  }

  @override
  State<ProviderRegSheet> createState() => _ProviderRegSheetState();
}

class _ProviderRegSheetState extends State<ProviderRegSheet> {
  bool get _isWifi => widget.kind == ProviderReg.kindWifi;

  final _companyCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'صنعاء');
  final _areaCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();

  bool _busy = false;
  bool _sent = false;
  bool _savedLocally = false; // true عندما يُحفظ التسجيل على الجهاز لانقطاع الاتصال
  String _error = '';

  @override
  void dispose() {
    _companyCtrl.dispose();
    _cityCtrl.dispose();
    _areaCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final company = _companyCtrl.text.trim();
    final city = _cityCtrl.text.trim();
    final contact = _contactCtrl.text.trim();
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');

    if (company.isEmpty) {
      setState(() => _error = _isWifi ? 'أدخل اسم شبكة الواي فاي' : 'أدخل اسم شركة التوصيل');
      return;
    }
    if (contact.isEmpty) {
      setState(() => _error = 'أدخل اسم المسؤول/المالك');
      return;
    }
    if (phone.length < 4) {
      setState(() => _error = 'أدخل رقم هاتف صحيح للتواصل');
      return;
    }
    if (city.isEmpty) {
      setState(() => _error = 'أدخل المدينة/القرية');
      return;
    }

    setState(() {
      _busy = true;
      _error = '';
    });
    final app = context.read<AppState>();

    try {
      // 1) الخادم أولاً — تسجيل حقيقي تصل إشعاراته للإدارة فوراً
      try {
        final res = await ApiClient.instance.post(
          Endpoints.registrySubmit,
          data: {
            'kind': widget.kind,
            'companyName': company,
            'contactName': contact,
            'phone': phone,
            'city': city,
            'area': _areaCtrl.text.trim().isEmpty ? null : _areaCtrl.text.trim(),
            'details': _detailsCtrl.text.trim().isEmpty ? null : _detailsCtrl.text.trim(),
          },
        );
        if (!mounted) return;
        if (res['ok'] == true) {
          setState(() {
            _busy = false;
            _sent = true;
            _savedLocally = false;
          });
          widget.onDone?.call();
          app.bump();
          return;
        }
      } on ApiException catch (e) {
        // رفض صريح من الخادم (statusCode موجود) — نعرض سببه ولا نحفظ محلياً؛
        // السقوط المحلي فقط عند انقطاع الاتصال
        if (e.statusCode != null) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = e.message;
          });
          return;
        }
        debugPrint('Registry submit offline — falling back to local: ${e.message}');
      }

      // 2) السقوط المحلي
      final r = await app.repo.submitProviderReg(
        userId: app.me?.id,
        kind: widget.kind,
        companyName: company,
        contactName: contact,
        phone: phone,
        city: city,
        area: _areaCtrl.text.trim().isEmpty ? null : _areaCtrl.text.trim(),
        details: _detailsCtrl.text.trim().isEmpty ? null : _detailsCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() => _busy = false);
      if (r.ok) {
        setState(() {
          _sent = true;
          _savedLocally = true;
        });
        widget.onDone?.call();
        app.bump();
      } else {
        setState(() => _error = r.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر إرسال طلب التسجيل — تحقق من اتصالك وحاول مجدداً';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final cs = Theme.of(context).colorScheme;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // رأس الورقة
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.06),
                border: Border(bottom: BorderSide(color: cs.primary.withValues(alpha: 0.15))),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
                    ),
                    alignment: Alignment.center,
                    child: Icon(_isWifi ? Icons.wifi_rounded : Icons.local_shipping_rounded, color: cs.primary, size: 24),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isWifi ? 'سجّل شبكة الواي فاي' : 'سجّل غرفة توصيل',
                          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context)),
                        ),
                        Text(
                          _isWifi ? 'أضف شبكتك بأنفسك — باقاتها وكروتها للعملاء' : 'انضم كغرفة توصيل تابعة للمنصة',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
                child: _sent ? _buildSent(cs) : _buildForm(cs),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSent(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: (_savedLocally ? A2Z.warnOf(context) : A2Z.okOf(context)).withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(color: _savedLocally ? A2Z.warnOf(context) : A2Z.okOf(context), width: 2),
            ),
            child: Icon(
              _savedLocally ? Icons.phonelink_lock_rounded : Icons.mark_email_read_rounded,
              size: 34,
              color: _savedLocally ? A2Z.warnOf(context) : A2Z.okOf(context),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _savedLocally ? 'حُفظ طلب التسجيل على الجهاز (محلياً — سيُرسل عند الاتصال)' : 'تم إرسال طلب التسجيل بنجاح',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(context)),
        ),
        const SizedBox(height: 6),
        Text(
          _savedLocally
              ? 'الخادم غير متاح الآن — طلبك محفوظ على هذا الجهاز وسيصل للإدارة عند عودة الاتصال.'
              : _isWifi
                  ? 'ستتم مراجعة بيانات شبكتك واعتمادها من الإدارة — ستصلك إشعارات بالنتيجة من شاشة الإشعارات.'
                  : 'ستتم مراجعة بيانات الغرفة واعتمادها من الإدارة — ستصلك إشعارات بالنتيجة من شاشة الإشعارات.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.5, color: A2Z.inkSoftOf(context)),
        ),
        const SizedBox(height: 18),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: cs.primary,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => Navigator.pop(context),
          child: const Text('تم — إغلاق', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
        ),
      ],
    );
  }

  Widget _buildForm(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.destructiveOf(context).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: A2Z.destructiveOf(context), size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(_error, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: A2Z.destructiveOf(context)))),
              ],
            ),
          ),
        ],
        _field(cs, ctrl: _companyCtrl, label: _isWifi ? 'اسم شبكة الواي فاي *' : 'اسم شركة التوصيل *',
            icon: _isWifi ? Icons.wifi_rounded : Icons.local_shipping_rounded, hint: _isWifi ? 'مثال: شبكة الأفق للإنترنت' : 'مثال: أسطول الأسرعة للتوصيل'),
        const SizedBox(height: 12),
        _field(cs, ctrl: _contactCtrl, label: 'اسم المسؤول / المالك *', icon: Icons.person_rounded, hint: 'الاسم الكامل'),
        const SizedBox(height: 12),
        _field(cs, ctrl: _phoneCtrl, label: 'رقم الهاتف للتواصل *', icon: Icons.phone_rounded, hint: '7xxxxxxxx', keyboard: TextInputType.phone, ltr: true),
        const SizedBox(height: 12),
        _field(cs, ctrl: _cityCtrl, label: 'المدينة / القرية *', icon: Icons.location_city_rounded, hint: 'صنعاء'),
        const SizedBox(height: 12),
        _field(cs, ctrl: _areaCtrl, label: _isWifi ? 'الحي / المنطقة المخدومة' : 'نطاق التغطية', icon: Icons.map_rounded, hint: _isWifi ? 'مثال: شارع الستين وضواحيه' : 'مثال: داخل المدينة + الطريق الرئيسي'),
        const SizedBox(height: 12),
        TextField(
          controller: _detailsCtrl,
          maxLines: 3,
          maxLength: 800,
          style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
          decoration: InputDecoration(
            labelText: _isWifi ? 'الباقات وأسعار الكروت (اختياري)' : 'عدد المركبات والطاقم (اختياري)',
            hintText: _isWifi ? 'مثال: باقة شهرية 5000، كرت أسبوعي 1500…' : 'مثال: 8 دراجات + 3 سيارات، طاقم 12 كابتن',
            prefixIcon: Icon(Icons.notes_rounded, color: cs.primary),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            counterText: '',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: cs.primary,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('إرسال طلب التسجيل للإدارة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
        ),
        const SizedBox(height: 8),
        Text(
          'الاعتماد للإدارة حصراً — يراجعون البيانات ويصلك إشعار فوري بالنتيجة',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
        ),
      ],
    );
  }

  Widget _field(ColorScheme cs, {
    required TextEditingController ctrl,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboard,
    bool ltr = false,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      textDirection: ltr ? TextDirection.ltr : null,
      style: TextStyle(fontSize: 13.5, color: A2Z.inkOf(context)),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: cs.primary),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
