// ============================================================
// A2Z HORIZON — رمز الدفع السري (6 أرقام) — REQ العميل 30/11
// «أقوم بإعداد رمز سري من ستة أرقام… وهو نفس الرمز عند عمليات دفع
// الفواتير والطلبات» — بوابة واحدة قبل كل عملية مالية مؤكدة (confirmMoney).
// يُخزَّن بصيغة SHA-256 في تفضيلات الجهاز ولا يُرسل للخادم أبداً.
// v16.53.0 (إصلاح P0 — مصفوفة السيناريوهات): الرمز مربوط بكل حساب على حدة
// (مفتاح لكل رقم هاتف) — رمز حساب لا يُقبل لحساب آخر على نفس الجهاز.
// ============================================================
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../state/app_state.dart';

/// خدمة رمز الدفع — تفعيل/تعطيل/تحقق + نافذة إدخال موحّدة
class PayPin {
  static const String _kHashLegacy = 'a2z.pay_pin_hash';
  static const String _kEnabledLegacy = 'a2z.pay_pin_enabled';
  static const String _kSetAtLegacy = 'a2z.pay_pin_set_at';
  static int _failedAttempts = 0;
  static DateTime? _blockedUntil;

  static String hash(String pin) => sha256.convert(utf8.encode('a2z-pin:$pin')).toString();

  static bool looksValid(String pin) => RegExp(r'^\d{6}$').hasMatch(pin);

  /// مفتاح لكل حساب — جوهر إصلاح P0
  static String _hashKey(String phone) => 'a2z.pay_pin_hash_$phone';
  static String _enabledKey(String phone) => 'a2z.pay_pin_enabled_$phone';
  static String _setAtKey(String phone) => 'a2z.pay_pin_set_at_$phone';

  /// ترحيل مرة واحدة: أول حساب يفتح بعد الترقية يرث رمز الجهاز القديم إن
  /// وُجد ثم يُحذف المفتاح القديم — فلا يطالب به أي حساب آخر على الجهاز.
  static Future<void> _migrateLegacy(SharedPreferences p, String phone) async {
    final legacy = p.getString(_kHashLegacy) ?? '';
    if (legacy.isEmpty) return;
    if ((p.getString(_hashKey(phone)) ?? '').isEmpty) {
      await p.setString(_hashKey(phone), legacy);
      await p.setBool(_enabledKey(phone), p.getBool(_kEnabledLegacy) ?? true);
      final at = p.getString(_kSetAtLegacy);
      if (at != null) await p.setString(_setAtKey(phone), at);
    }
    await p.remove(_kHashLegacy);
    await p.remove(_kEnabledLegacy);
    await p.remove(_kSetAtLegacy);
  }

  /// هاتف حساب الجلسة الحالية من السياق (أو المُمرَّر صراحة)
  static String? _sessionPhone(BuildContext context) {
    try {
      return context.read<AppState>().me?.phone;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> enabledFor(String? phone) async {
    final ph = (phone ?? '').trim();
    if (ph.isEmpty) return false;
    final p = await SharedPreferences.getInstance();
    await _migrateLegacy(p, ph);
    final h = p.getString(_hashKey(ph)) ?? '';
    return (p.getBool(_enabledKey(ph)) ?? false) && h.isNotEmpty;
  }

  static Future<void> setPinFor(String phone, String pin) async {
    if (!looksValid(pin)) throw ArgumentError('رمز الدفع يجب أن يكون 6 أرقام');
    final ph = phone.trim();
    final p = await SharedPreferences.getInstance();
    await p.setString(_hashKey(ph), hash(pin));
    await p.setBool(_enabledKey(ph), true);
    await p.setString(_setAtKey(ph), DateTime.now().toIso8601String());
  }

  static Future<void> disableFor(String phone) async {
    final ph = phone.trim();
    final p = await SharedPreferences.getInstance();
    await p.remove(_hashKey(ph));
    await p.setBool(_enabledKey(ph), false);
  }

  static Future<bool> verifyFor(String? phone, String pin) async {
    if (!looksValid(pin)) return false;
    final ph = (phone ?? '').trim();
    if (ph.isEmpty) return false;
    final p = await SharedPreferences.getInstance();
    await _migrateLegacy(p, ph);
    final h = p.getString(_hashKey(ph)) ?? '';
    return h.isNotEmpty && h == hash(pin);
  }

  /// إن كان الرمز مفعّلاً: اطلب إدخاله قبل تنفيذ العملية. يعيد true إن كان صحيحاً أو غير مفعّل.
  static Future<bool> ensureUnlocked(BuildContext context, {String? reason}) async {
    if (!(await enabledFor(_sessionPhone(context)))) return true;
    if (!context.mounted) return false;
    final ok = await prompt(context, reason: reason);
    return ok;
  }

  /// نافذة إدخال الرمز — محمية بحد 5 محاولات مع حظر مؤقت لمنع التخمين
  static Future<bool> prompt(BuildContext context, {String? reason, bool cancellable = true, String? phone}) async {
    final ph = phone ?? _sessionPhone(context);
    if ((ph ?? '').trim().isEmpty) return true; // لا حساب جلسة → لا رمز يُطلب
    while (true) {
      if (_blockedUntil != null && _blockedUntil!.isAfter(DateTime.now())) {
        final remainingMins = _blockedUntil!.difference(DateTime.now()).inMinutes + 1;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('محاولات خاطئة متكررة — الحساب محمي مؤقتاً لمدة $remainingMins دقيقة'),
            backgroundColor: const Color(0xFFB91C1C),
          ),
        );
        return false;
      }
      final entered = await showDialog<String>(
        context: context,
        barrierDismissible: cancellable,
        builder: (ctx) => _PinDialog(
          title: 'رمز الدفع السري',
          message: reason ?? 'أدخل رمزك السري (6 أرقام) لإتمام العملية',
          confirmLabel: 'تأكيد',
          cancellable: cancellable,
        ),
      );
      if (entered == null) return false;
      if (await verifyFor(ph, entered)) {
        _failedAttempts = 0;
        _blockedUntil = null;
        return true;
      }
      _failedAttempts++;
      if (_failedAttempts >= 5) {
        _blockedUntil = DateTime.now().add(const Duration(minutes: 5));
        _failedAttempts = 0;
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إيقاف محاولات إدخال الرمز مؤقتاً لمدة 5 دقائق لحماية الحساب'),
            backgroundColor: Color(0xFFB91C1C),
          ),
        );
        return false;
      }
      if (!context.mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('رمز الدفع غير صحيح — تبقى ${5 - _failedAttempts} محاولات'),
          backgroundColor: const Color(0xFFB91C1C),
        ),
      );
    }
  }

  /// نافذة ضبط/تغيير الرمز: تتحقق من الرمز الحالي إن كان مفعّلاً ثم تطلب الجديد مرتين.
  /// تعيد true عند الحفظ. تُستخدم من الإعدادات وبعد أول تسجيل دخول.
  static Future<bool> showSetPinSheet(BuildContext context, {String? intro}) async {
    final phone = (_sessionPhone(context) ?? '').trim();
    if (phone.isEmpty) return false; // لا جلسة حساب → لا يعيّن رمزاً
    final isOn = await enabledFor(phone);
    if (isOn) {
      final okCurrent = await prompt(context, reason: 'أدخل رمزك الحالي لتغييره');
      if (!okCurrent) return false;
    }
    final result = await showModalBottomSheet<_PinSetupResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _PinSetupSheet(intro: intro, changing: isOn),
    );
    if (result == null) return false;
    if (result.remove) {
      await disableFor(phone);
      return true;
    }
    await setPinFor(phone, result.pin!);
    return true;
  }

  /// عرض دعوة إعداد رمز الدفع مرة واحدة لكل رقم هاتف — تُستدعى من Shell
  /// (بعد جاهزية الواجهة الحية) وليس من شاشة الدخول التي تُدمَّر أثناء الانتقال.
  /// إصلاح REQ العميل: زر «الآن» كان يفعل شيئاً غير مرئي أحياناً — أصبح
  /// القرار يعود للحوار نفسه (نتيجة واضحة الآن/لاحقاً)، وفتح ورقة الإعداد
  /// يتم بعد اكتمال إغلاق الحوار بعُمل إطار، مع عدم حرق «مرة واحدة» إلا بعد
  /// إجابة المستخدم فعلاً حتى لا تضيع الدعوة إن فشل العرض.
  static Future<void> maybeOfferSetup(BuildContext context, AppState app) async {
    final me = app.me;
    if (me == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'a2z.pay_pin_offered_for_${me.phone}';
      if (prefs.getBool(key) == true) return;
      if (!context.mounted) return;
      await Future.delayed(const Duration(milliseconds: 800));
      if (!context.mounted) return;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(children: [
            Icon(Icons.lock_outline_rounded, color: Theme.of(ctx).colorScheme.primary),
            const SizedBox(width: 8),
            const Text('رمز الدفع السري', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
          content: const Text(
            'عيّن رمزاً من 6 أرقام يُطلب عند دفع الفواتير والطلبات لحماية أموالك. يمكنك تعديله لاحقاً من الإعدادات ← الأمان ورمز الدفع.',
            style: TextStyle(height: 1.6, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'later'),
              child: const Text('لاحقاً', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'now'),
              child: const Text('الآن', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      // القرار اتخذ — لا تُكرر الدعوة لهذا الرقم بعد الآن
      await prefs.setBool(key, true);
      if (choice == 'now' && context.mounted) {
        // ننتظر اكتمال أنيميشن إغلاق الحوار قبل فتح الورقة من سياق حي
        await Future.delayed(const Duration(milliseconds: 280));
        if (!context.mounted) return;
        await showSetPinSheet(context, intro: 'اختر رمزاً يسهل تذكره ويصعب تخمينه');
      }
    } catch (_) {}
  }

  /// تُولَّد مرة واحدة كرمز تحقق في سيناريو «الأولى بعد التثبيت» (عرض فقط للتجربة)
  static String demoCode() => (100000 + Random.secure().nextInt(900000)).toString();
}

class _PinSetupResult {
  final String? pin;
  final bool remove;
  const _PinSetupResult({this.pin, this.remove = false});
}

class _PinSetupSheet extends StatefulWidget {
  final String? intro;
  final bool changing;
  const _PinSetupSheet({this.intro, required this.changing});
  @override
  State<_PinSetupSheet> createState() => _PinSetupSheetState();
}

class _PinSetupSheetState extends State<_PinSetupSheet> {
  final _c1 = TextEditingController();
  final _c2 = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _c1.dispose();
    _c2.dispose();
    super.dispose();
  }

  void _save() {
    final a = _c1.text.trim();
    final b = _c2.text.trim();
    if (!PayPin.looksValid(a)) {
      setState(() => _err = 'الرمز يجب أن يتكوّن من 6 أرقام');
      return;
    }
    if (a == '000000' || a == '123456') {
      setState(() => _err = 'اختر رمزاً أقل سهولة — 000000 و123456 ممنوعان');
      return;
    }
    if (a != b) {
      setState(() => _err = 'الرمزان غير متطابقين');
      return;
    }
    Navigator.pop(context, _PinSetupResult(pin: a));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: cs.outline, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.pin_rounded, color: cs.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.changing ? 'تغيير رمز الدفع' : 'عيّن رمز الدفع السري', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: cs.onSurface)),
                      Text(
                        widget.intro ?? 'رمز من 6 أرقام يُطلب عند دفع الفواتير والطلبات — لا تشاركه مع أحد',
                        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _c1,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              obscureText: true,
              obscuringCharacter: '•',
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 6),
              decoration: const InputDecoration(labelText: 'الرمز الجديد', counterText: '', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _c2,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              obscureText: true,
              obscuringCharacter: '•',
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 6),
              decoration: const InputDecoration(labelText: 'أعد إدخال الرمز', counterText: '', border: OutlineInputBorder()),
            ),
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(_err!, style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w800, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: cs.primary),
              child: const Text('حفظ الرمز', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('لاحقاً', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
            ),
            if (widget.changing) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, const _PinSetupResult(remove: true)),
                child: const Text('إزالة الرمز (تعطيل الحماية)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFFB91C1C))),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PinDialog extends StatefulWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final bool cancellable;
  const _PinDialog({required this.title, required this.message, required this.confirmLabel, required this.cancellable});
  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _c = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Icon(Icons.lock_rounded, color: cs.primary, size: 22),
          const SizedBox(width: 8),
          Text(widget.title, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.message, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, height: 1.5)),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            obscureText: true,
            obscuringCharacter: '•',
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 24, letterSpacing: 6),
            decoration: InputDecoration(
              counterText: '',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              errorText: _err,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        if (widget.cancellable) TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء', style: TextStyle(fontWeight: FontWeight.w800))),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }

  void _submit() {
    final v = _c.text.trim();
    if (!PayPin.looksValid(v)) {
      setState(() => _err = '6 أرقام');
      return;
    }
    Navigator.pop(context, v);
  }
}
