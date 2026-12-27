// ============================================================
// A2Z HORIZON — مراوغة المدخلات (Debounce) — v16.46.3
// يمنع إطلاق البحث/الطلبات المتكررة مع كل حرف يُكتب: آخر استدعاء فقط
// يُنفَّذ بعد فترة هدوء. تُستعمل لحقول البحث وقوائم الاقتراحات.
// ============================================================
import 'dart:async';

/// مراوِج بسيط لمتصفح واحد: كل استدعاء جديد يلغي المؤقّت السابق.
///
/// الاستعمال داخل StatefulWidget:
/// ```dart
/// final _debounce = Debouncer();
/// TextField(onChanged: (q) => _debounce(() => _runSearch(q)));
/// // في dispose(): _debounce.dispose();
/// ```
class Debouncer {
  Debouncer({this.delay = const Duration(milliseconds: 350)});

  /// فترة الهدوء قبل تنفيذ آخر استدعاء.
  final Duration delay;

  Timer? _timer;
  void Function()? _action;

  /// ينفّذ [action] بعد [delay] من آخر استدعاء متتالٍ.
  void call(void Function() action) {
    _timer?.cancel();
    _action = action;
    _timer = Timer(delay, () {
      _timer = null;
      _action = null;
      action();
    });
  }

  /// ينفّذ الاستدعاء المعلّق فوراً إن وُجد ثم يلغيه (مثلاً عند الإرسال).
  void flush() {
    final void Function()? action = _action;
    if (action == null) return;
    _timer?.cancel();
    _timer = null;
    _action = null;
    action();
  }

  /// يلغي الاستدعاء المعلّق دون تنفيذه.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _action = null;
  }

  /// هل يوجد استدعاء معلّق لم يُنفَّذ بعد؟
  bool get isPending => _timer != null;

  /// يُستدعى في dispose() لتحرير المؤقّت.
  void dispose() => cancel();
}
