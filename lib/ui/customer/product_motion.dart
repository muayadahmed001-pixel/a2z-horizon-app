// ============================================================
// A2Z HORIZON — حركات عرض المنتجات (v16.48 — طلب العميل 02/01)
// «أريد تحسين تجربة عرض المنتجات لتكون أكثر حيوية وتفاعلية وجاذبية»
// ضمن قواعد صارمة: لا تغيير منطق الإدخال/التسعير/السلة، ولا بيانات
// جديدة — حركات فقط فوق الواجهة القائمة، كلها تحترم إعدادات تقليل
// الحركة (A2ZMotion.reduced) والهوية البصرية المعتمدة.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// دخول متدرج لبطاقات المنتجات: ظهور بتلاشٍ + إزاحة صغيرة لأعلى،
/// بفارق زمني قصير بين البطاقات المتتالية (حد أقصى 12 بطاقة مرئية
/// فيبدو التدرج طبيعياً بلا انتظار في القوائم الطويلة).
/// تُشغَّل مرة واحدة في عمر الويدجت فقط — إعادة البناء (مفضلة/تحديث)
/// لا تعيد الحركة.
class ProductEntrance extends StatefulWidget {
  final int index;
  final Widget child;
  const ProductEntrance({super.key, required this.index, required this.child});

  @override
  State<ProductEntrance> createState() => _ProductEntranceState();
}

class _ProductEntranceState extends State<ProductEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _a;
  late final Animation<Offset> _o;

  bool _started = false;

  @override
  void initState() {
    super.initState();
    // v16.53.1 (عيب اكتشفه وكيل UX — اختبار role_customer_core أحمر):
    // قراءة إعداد «تقليل الحركة» تحتاج MediaQuery، وقراءته داخل initState
    // ممنوعة (dependOnInheritedWidget قبل اكتمال initState) — كان يعمل في
    // الإصدار النهائي لأن asserts محذوفة وينفجر في الاختبارات. البدء مؤجَّل.
    _c = AnimationController(vsync: this, duration: A2ZMotion.slow);
    _a = CurvedAnimation(parent: _c, curve: A2ZMotion.curve);
    _o = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(_a);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (A2ZMotion.reduced(context)) _c.duration = Duration.zero;
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _a,
      child: SlideTransition(position: _o, child: widget.child),
    );
  }
}

/// نبضة قلب المفضلة: قفزة صغيرة (0.8 → 1.0 مع ارتداد) عند تغيّر الحالة —
// تأكيد بصري فوري للنقر يبقى أقل من ربع ثانية.
class FavPulseHeart extends StatefulWidget {
  final bool isFav;
  final Color color;
  final double size;
  const FavPulseHeart({super.key, required this.isFav, required this.color, this.size = 20});

  @override
  State<FavPulseHeart> createState() => _FavPulseHeartState();
}

class _FavPulseHeartState extends State<FavPulseHeart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    // v16.53.1: نفس عيب initState أعلاه — المدة تُضبط في didChangeDependencies
    _c = AnimationController(
      vsync: this,
      duration: A2ZMotion.base,
      lowerBound: 0,
      upperBound: 1,
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.82), weight: 35),
      TweenSequenceItem(
        tween: Tween(begin: 0.82, end: 1.12).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 40,
      ),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0), weight: 25),
    ]).animate(_c);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.duration = A2ZMotion.durationOf(context, A2ZMotion.base);
  }

  @override
  void didUpdateWidget(covariant FavPulseHeart old) {
    super.didUpdateWidget(old);
    if (old.isFav != widget.isFav) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Icon(
        widget.isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: widget.color,
        size: widget.size,
      ),
    );
  }
}

/// وميض الإضافة السريعة: تحوّل سلس للون الزر وأيقونته (+ → ✓)
// بدل التبديل الفوري — بتلاشٍ متقاطع قصير يحترم تقليل الحركة.
class QuickAddFlash extends StatelessWidget {
  final bool added;
  final Widget plusIcon;
  final Widget checkIcon;
  const QuickAddFlash({super.key, required this.added, required this.plusIcon, required this.checkIcon});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: A2ZMotion.durationOf(context, A2ZMotion.fast),
      switchInCurve: A2ZMotion.curveOf(context),
      switchOutCurve: A2ZMotion.curveOf(context),
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
      child: added ? checkIcon : plusIcon,
    );
  }
}
