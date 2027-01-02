// ============================================================
// A2Z HORIZON — ويدجت مشتركة (مطابقة لطبقة bits.tsx في الويب)
// SectionHead / StatTile / StatusChip / EmptyState / ConfirmMoney / MoneyText
// ============================================================
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/pay_pin.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import 'deluxe_feedback.dart';
import 'premium.dart';
import 'sheets.dart';

export 'deluxe_feedback.dart';

class SectionHead extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String? sub;
  final Widget? action;

  const SectionHead({super.key, required this.icon, required this.title, this.sub, this.action});

  static IconData iconForEmoji(String emoji) {
    switch (emoji) {
      case '🏪': return Icons.storefront_rounded;
      case '🧺': return Icons.shopping_basket_rounded;
      case '📦': return Icons.inventory_2_rounded;
      case '🍽️': return Icons.restaurant_rounded;
      case '🛍️': return Icons.shopping_bag_rounded;
      case '🧾': return Icons.receipt_long_rounded;
      case '👥': return Icons.people_alt_rounded;
      case '🏛': return Icons.account_balance_rounded;
      case '⚙️': return Icons.settings_rounded;
      case '🔒': return Icons.lock_rounded;
      case '🛡️': return Icons.shield_rounded;
      case '💱': return Icons.currency_exchange_rounded;
      case '📤': return Icons.upload_rounded;
      case '📥': return Icons.download_rounded;
      case '⛔': return Icons.block_rounded;
      case '📊': return Icons.bar_chart_rounded;
      case '⚡': return Icons.bolt_rounded;
      case '💬': return Icons.chat_bubble_outline_rounded;
      case '💰': return Icons.monetization_on_rounded;
      case '💳': return Icons.credit_card_rounded;
      case '💵': return Icons.payments_rounded;
      case '🔑': return Icons.vpn_key_rounded;
      case '🥇': return Icons.workspace_premium_rounded;
      case '🛵': return Icons.two_wheeler_rounded;
      case '🚚': return Icons.local_shipping_rounded;
      case '📍': return Icons.pin_drop_rounded;
      case '🏷️': return Icons.label_rounded;
      case '📄': return Icons.description_rounded;
      case '🏗️': return Icons.construction_rounded;
      case '⚖️': return Icons.balance_rounded;
      case '🔧': return Icons.build_rounded;
      case '📜': return Icons.history_edu_rounded;
      case '👤': return Icons.person_rounded;
      case '🏠': return Icons.home_rounded;
      case '🏢': return Icons.business_rounded;
      case '⭐': return Icons.star_rounded;
      case '👨‍👩‍👧': return Icons.family_restroom_rounded;
      case '📒': return Icons.menu_book_rounded;
      case '🎁': return Icons.card_giftcard_rounded;
      case '✅': return Icons.fact_check_rounded;
      case '🔐': return Icons.lock_open_rounded;
      case '📱': return Icons.phone_iphone_rounded;
      case '💼': return Icons.work_history_rounded;
      case '☕': return Icons.local_cafe_rounded;
      case '🍔': return Icons.fastfood_rounded;
      case '🍕': return Icons.local_pizza_rounded;
      case '🥦': return Icons.eco_rounded;
      case '👕': return Icons.checkroom_rounded;
      case '💻': return Icons.devices_other_rounded;
      case '🛒': return Icons.shopping_cart_rounded;
      case '🎯': return Icons.track_changes_rounded;
      case '🔔': return Icons.notifications_rounded;
      case '🔄': return Icons.refresh_rounded;
      case '✨': return Icons.auto_awesome_rounded;
      case '📈': return Icons.trending_up_rounded;
      case '📉': return Icons.trending_down_rounded;
      case '🤝': return Icons.handshake_rounded;
      case '🏆': return Icons.emoji_events_rounded;
      case '💡': return Icons.lightbulb_rounded;
      case '🚀': return Icons.rocket_launch_rounded;
      case '🌐': return Icons.language_rounded;
      case '🔍': return Icons.search_rounded;
      case '❌': return Icons.cancel_rounded;
      case '⚠️': return Icons.warning_amber_rounded;
      case 'ℹ️': return Icons.info_outline_rounded;
      case '⬇️': return Icons.arrow_downward_rounded;
      case '🏧': return Icons.local_atm_rounded;
      case '⇄': return Icons.swap_horiz_rounded;
      case '↩️': return Icons.replay_rounded;
      case '📘': return Icons.menu_book_rounded;
      case '🪙': return Icons.monetization_on_rounded;
      case '🧰': return Icons.grid_view_rounded;
      case '📶': return Icons.wifi_rounded;
      case '🎮': return Icons.sports_esports_rounded;
      case '📷': return Icons.qr_code_scanner_rounded;
      case '📕': return Icons.menu_book_rounded;
      case '🗺️': return Icons.map_rounded;
      default: return Icons.widgets_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final IconData iconData = icon is IconData ? (icon as IconData) : iconForEmoji(icon.toString());
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(A2Z.rMd),
              border: Border.all(color: cs.primary.withValues(alpha: 0.22), width: 1.2),
            ),
            alignment: Alignment.center,
            child: Icon(iconData, color: cs.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
                if (sub != null && sub!.isNotEmpty)
                  Text(sub!, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), height: 1.5), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  final String label;
  final dynamic icon;
  final String value;
  final String? sub;
  final Color? tone;

  const StatTile({super.key, required this.label, required this.icon, required this.value, this.sub, this.tone});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final IconData iconData = icon is IconData ? (icon as IconData) : SectionHead.iconForEmoji(icon.toString());
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(A2Z.rLg),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconData, size: 18, color: cs.primary),
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(label, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600), maxLines: 1),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: tone ?? A2Z.inkOf(context), fontFamily: 'A2Z')),
          ),
          if (sub != null) Text(sub!, style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
        ],
      ),
    );
  }
}

/// رقاقة حالة ملوّنة دلالياً (M3)
class StatusChip extends StatelessWidget {
  final String label;
  final String tone; // ok / warn / bad / info / mute
  final bool small;

  const StatusChip(this.label, {super.key, this.tone = 'info', this.small = false});

  Color _bg(BuildContext context) {
    switch (tone) {
      case 'ok':
        return A2Z.okSoftOf(context);
      case 'warn':
        return A2Z.warnSoftOf(context);
      case 'bad':
        return A2Z.badSoftOf(context);
      case 'info':
        return Theme.of(context).colorScheme.primaryContainer;
      default:
        return A2Z.mutedOf(context);
    }
  }

  Color _fg(BuildContext context) {
    switch (tone) {
      case 'ok':
        return A2Z.okOf(context);
      case 'warn':
        return A2Z.warnOf(context);
      case 'bad':
        return A2Z.destructiveOf(context);
      case 'info':
        return Theme.of(context).colorScheme.onPrimaryContainer;
      default:
        return A2Z.ink3Of(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 3 : 4),
      decoration: BoxDecoration(color: _bg(context), borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(color: _fg(context), fontSize: small ? 10.5 : 12, fontWeight: FontWeight.w700)),
    );
  }
}

class EmptyState extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String? sub;

  const EmptyState({super.key, required this.icon, required this.title, this.sub});

  @override
  Widget build(BuildContext context) {
    final IconData iconData = icon is IconData ? icon : SectionHead.iconForEmoji(icon.toString());
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                shape: BoxShape.circle,
                border: Border.all(color: cs.primary.withValues(alpha: 0.28), width: 1.5),
              ),
              alignment: Alignment.center,
              child: Icon(iconData, size: 34, color: cs.primary),
            ),
            const SizedBox(height: 14),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15), textAlign: TextAlign.center),
            if (sub != null) ...[
              const SizedBox(height: 6),
              Text(sub!, style: TextStyle(fontSize: 12.5, color: A2Z.ink3Of(context), height: 1.6), textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  final String? label;
  const LoadingView({super.key, this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (label != null) ...[const SizedBox(height: 12), Text(label!, style: TextStyle(color: A2Z.ink3Of(context), fontSize: 13))],
        ],
      ),
    );
  }
}

/// FutureBuilder يحتفظ بالاستعلام عبر إعادة بناء الوالدين (v16.46.3 PERF-ROLES).
///
/// كان `FutureBuilder(future: app.repo.x())` داخل build يعيد تنفيذ الاستعلام
/// مع كل إعادة بناء — أي مع كل notifyListeners من AppState (استطلاع كل ٢٥ ث،
/// كل مزامنة وكل حركة) — فيُعاد الاستعلام ويومض مؤشر التحميل. هنا يُنفَّذ
/// [loader] مرة عند التركيب ومرة أخرى فقط عند تغيّر [reloadToken] (سحب
/// التحديث أو إجراء يغيّر البيانات)؛ ويُمرَّر [builder] كما هو إلى FutureBuilder.
class A2ZMemoFuture<T> extends StatefulWidget {
  const A2ZMemoFuture({
    super.key,
    required this.loader,
    required this.builder,
    this.reloadToken,
  });

  /// ينشئ الاستعلام/الطلب (يُستدعى عند التركيب وعند تغيّر [reloadToken] فقط).
  final Future<T> Function() loader;

  /// بانية العرض نفسها التي يمرَّرها FutureBuilder.
  final AsyncWidgetBuilder<T> builder;

  /// أي قيمة: تغيّرها (مثلاً عدّاد يُزاد في setState) يعيد التحميل.
  final Object? reloadToken;

  @override
  State<A2ZMemoFuture<T>> createState() => _A2ZMemoFutureState<T>();
}

class _A2ZMemoFutureState<T> extends State<A2ZMemoFuture<T>> {
  late Future<T> _future;

  /// جيل مزامنة الخادم (عقد v16.4.7): الصفحات الحية تعيد التحميل مع كل دورة
  /// `refresh()` (استطلاع كل ٢٥ ث) كما كانت تفعل FutureBuilder داخل build — لكن
  /// بلا وميض: FutureBuilder يُبقي بيانات الدورة السابقة أثناء الانتظار.
  int _lastGen = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final int gen;
    try {
      gen = context.select<AppState, int>((AppState s) => s.serverGeneration);
    } catch (_) {
      return; // بلا مزوّد حالة (معرض المكوّنات) — لا جيل يُتْبَع
    }
    if (_lastGen == -1) {
      _lastGen = gen; // أول بناء: محمَّل أصلاً في initState
      return;
    }
    if (gen != _lastGen) {
      _lastGen = gen;
      _future = widget.loader();
    }
  }

  @override
  void initState() {
    super.initState();
    _future = widget.loader();
  }

  @override
  void didUpdateWidget(covariant A2ZMemoFuture<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reloadToken != oldWidget.reloadToken) {
      _future = widget.loader();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(future: _future, builder: widget.builder);
  }
}

/// RefreshIndicator + A2ZMemoFuture بعداد داخلي (v16.46.3 PERF-ROLES).
///
/// يعوّض النمط المنتشر `RefreshIndicator(onRefresh: () => app.bump(),
/// child: FutureBuilder(future: app.fetchX()))` حيث كان الطلب يعاد مع كل
/// notify؛ الآن يُعاد فقط عند السحب أو عند تغيّر [reloadToken] (فلتر، عدّاد
/// من الشاشة الأم بعد إجراء). [onRefresh] خطاف اختياري (مثل app.bump) يُستدعى
/// قبل إعادة التحميل، ويبقى مؤشر السحب حتى وصول البيانات.
class A2ZMemoRefresh<T> extends StatefulWidget {
  const A2ZMemoRefresh({
    super.key,
    required this.loader,
    required this.builder,
    this.onRefresh,
    this.reloadToken,
    this.color,
  });

  final Future<T> Function() loader;
  final AsyncWidgetBuilder<T> builder;

  /// خطاف قبل إعادة التحميل (مثلاً app.bump() لتحديث باقي حالة التطبيق).
  final Future<void> Function()? onRefresh;

  /// تغيّره يعيد التحميل (فلتر/عدّاد من الشاشة الأم).
  final Object? reloadToken;

  /// لون مؤشر السحب (يُمرَّر إلى RefreshIndicator).
  final Color? color;

  @override
  State<A2ZMemoRefresh<T>> createState() => _A2ZMemoRefreshState<T>();
}

class _A2ZMemoRefreshState<T> extends State<A2ZMemoRefresh<T>> {
  late Future<T> _future = widget.loader();

  /// جيل مزامنة الخادم (عقد v16.4.7): الصفحات الحية تعيد التحميل مع كل دورة
  /// `refresh()` (استطلاع كل ٢٥ ث) كما كانت تفعل FutureBuilder داخل build — لكن
  /// بلا وميض: FutureBuilder يُبقي بيانات الدورة السابقة أثناء الانتظار.
  int _lastGen = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final int gen;
    try {
      gen = context.select<AppState, int>((AppState s) => s.serverGeneration);
    } catch (_) {
      return; // بلا مزوّد حالة (معرض المكوّنات) — لا جيل يُتْبَع
    }
    if (_lastGen == -1) {
      _lastGen = gen; // أول بناء: محمَّل أصلاً في initState
      return;
    }
    if (gen != _lastGen) {
      _lastGen = gen;
      _future = widget.loader();
    }
  }

  @override
  void didUpdateWidget(covariant A2ZMemoRefresh<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reloadToken != oldWidget.reloadToken) _future = widget.loader();
  }

  Future<void> _onRefresh() async {
    await widget.onRefresh?.call();
    if (!mounted) return;
    final Future<T> next = widget.loader();
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: widget.color,
      onRefresh: _onRefresh,
      child: FutureBuilder<T>(future: _future, builder: widget.builder),
    );
  }
}

/// بطاقة معلومة مفتاح/قيمة
class KV extends StatelessWidget {
  final String k;
  final String v;
  final Color? vColor;
  final bool bold;

  const KV(this.k, this.v, {super.key, this.vColor, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(k, style: TextStyle(fontSize: 12.5, color: A2Z.ink3Of(context)))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w600 : FontWeight.w500, color: vColor ?? A2Z.inkOf(context), fontFamily: 'A2Z'),
            ),
          ),
        ],
      ),
    );
  }
}

/// حوار تأكيد مالي — يعرض المبلغ والعملة والأثر قبل التنفيذ (متطلب تصميم الويب)
Future<bool> confirmMoney(
  BuildContext context, {
  required String title,
  required String amountLine,
  String? sub,
  String confirmLabel = 'تأكيد',
  bool danger = false,
}) async {
  final ok = await A2ZDialogs.confirm(
    context,
    title: title,
    message: sub ?? '',
    amountLine: amountLine,
    confirmLabel: confirmLabel,
    danger: danger,
  );
  if (!ok) return false;
  // REQ العميل 30/11: نفس الرمز السري (6 أرقام) المستخدم عند دفع الفواتير والطلبات —
  // يُطلب بعد التأكيد وقبل تنفيذ أي عملية مالية إن كان مفعّلاً من الإعدادات
  if (!context.mounted) return false;
  return PayPin.ensureUnlocked(context, reason: '$title\n$amountLine');
}

void toast(BuildContext context, String msg, {bool error = false, bool warning = false}) {
  // v16.9.16 (REQ العميل «ليس انه يقول تم الحفظ ولم يحفظ»): التحذير ينوع الرسالة —
  // نجاح كامل (أخضر) / حُفظ محلياً فقط بانتظار الخادم (برتقالي) / فشل (أحمر)
  // مدة القراءة: رسائل الرفض المالي تبقى أطول (4.5 ثانية) حتى يقرأها الكاشير
  // قبل أن تختفي — كانت 2.8 ثانية فتضيع رسالة «لا يوجد نقد غير مودَع» سريعاً.
  A2ZToast.show(
    context,
    msg,
    type: error
        ? ToastType.error
        : warning
            ? ToastType.warning
            : ToastType.success,
    duration: error
        ? const Duration(milliseconds: 4500)
        : warning
            ? const Duration(milliseconds: 3800)
            : const Duration(milliseconds: 2800),
  );
}

// ============================================================
// v16.46.5 (QA rider #2): روابط الاتصال والواتساب عبر مساعد واحد —
// روابط tel: على الويب تفتح about:blank فتُفرغ الصفحة (عيب QA)، فيُنسخ
// الرقم إلى الحافظة بدلاً منها؛ وبقية المنصات تفتح التطبيق كما كان.
// ============================================================

/// نسخ رقم اتصال إلى الحافظة مع إشعار — بديل الويب الآمن لفتح تطبيق الهاتف
void a2zCopyPhone(BuildContext context, String digits) {
  Clipboard.setData(ClipboardData(text: digits));
  toast(context, 'تم نسخ الرقم — استخدمه من تطبيق الهاتف');
}

/// فتح طلب اتصال هاتفي برقم [phone]: على الويب تُنسخ الأرقام إلى الحافظة
/// (روابط tel: تفرّغ الصفحة هناك)، وعلى بقية المنصات يُفتح تطبيق الهاتف
/// برسالة عربية عند تعذر الفتح.
Future<void> a2zLaunchCall(BuildContext context, String? phone) async {
  final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) {
    toast(context, 'رقم الهاتف غير متاح', error: true);
    return;
  }
  if (kIsWeb) {
    a2zCopyPhone(context, digits);
    return;
  }
  try {
    final launched = await launchUrl(Uri(scheme: 'tel', path: digits), mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
  } catch (_) {
    if (context.mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
  }
}

/// فتح محادثة واتساب مع [phone] عبر wa.me: رابط https يفتح على الويب أيضاً،
/// وعند تعذر فتحه يُنسخ الرقم إلى الحافظة. الأرقام المحلية اليمنية
/// (9 أرقام تبدأ بـ7) تُسبق بمفتاح 967، و[message] نص اختياري للرسالة.
Future<void> a2zLaunchWhatsApp(BuildContext context, String? phone, {String? message}) async {
  var digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.length == 9 && digits.startsWith('7')) digits = '967$digits';
  if (digits.isEmpty) {
    toast(context, 'رقم الهاتف غير متاح', error: true);
    return;
  }
  final uri = Uri.parse('https://wa.me/$digits${message == null ? '' : '?text=${Uri.encodeComponent(message)}'}');
  void fallback() {
    if (!context.mounted) return;
    if (kIsWeb) {
      a2zCopyPhone(context, digits);
    } else {
      toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
    }
  }

  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) fallback();
  } catch (_) {
    fallback();
  }
}

/// شريط علوي مخصص لصفحات الأدوار (خلفية بيضاء + أفاتار + إشعارات)
class A2ZAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final List<Widget>? actions;

  const A2ZAppBar({super.key, required this.title, this.subtitle, this.actions});

  @override
  Widget build(BuildContext context) {
    // v16.46.3 (PERF-ROLES): الشريط يشاهد خانتين فقط (تعدد البوابات + الوضع
    // الليلي) بدل كل حالة التطبيق — كان يُعاد بناؤه مع كل notify (استطلاق كل
    // ٢٥ ث، مزامنة، كل حركة) في كل الصفحات التي تستعمله. الإجراءات عبر read.
    final ({bool multiPortal, bool night}) s = context.select<AppState, ({bool multiPortal, bool night})>(
      (AppState a) => (multiPortal: a.availablePortals.length > 1, night: a.isNight),
    );
    final AppState app = context.read<AppState>();
    // إصلاح موحد: زر تبديل البوابات الواضح + زر الثيم الحقيقي في كل الشاشات
    // التي تستخدم A2ZAppBar (POS/السائق/الإدارة/التاجر/الصفحات الفرعية)
    // زر تبديل البوابة في شريط التطبيق مضغوط (أيقونة فقط): الشريحة الكاملة كانت
    // تتراكب مع العنوان على الشاشات الضيقة. الشريحة الكاملة تبقى في A2ZHeader.
    final defaultActions = <Widget>[
      if (s.multiPortal)
        IconButton(
          icon: const Icon(Icons.swap_horiz_rounded),
          tooltip: 'تبديل البوابة',
          style: IconButton.styleFrom(
            fixedSize: const Size(44, 44),
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
          ),
          onPressed: () => const PortalSwitchPill().openPortalSheet(context),
        ),
      IconButton(
        icon: Icon(s.night ? Icons.wb_sunny_rounded : Icons.nightlight_round),
        tooltip: s.night ? 'الوضع الفاتح' : 'الوضع الليلي',
        // v16.30 (QA): كان زر الثيم 40x40 ملاصقاً لحافة الشاشة في كل الصفحات
        style: IconButton.styleFrom(
          fixedSize: const Size(44, 44),
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.zero,
        ),
        onPressed: app.toggleTheme,
      ),
      if (actions != null) ...actions!,
    ];
    // v15.4.1: دعم عنوان فرعي (يُستخدم من صفحات التاجر بدل AppBar اليدوي
    // الذي كان يخفي النص فوق الخلفية الزرقاء)
    final canPop = Navigator.canPop(context);
    return AppBar(
      // زر رجوع بتلميح عربي (التلميح الافتراضي «Back» إنجليزي لعدم وجود ترجمة Material)
      leading: canPop
          ? IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'رجوع',
              onPressed: () => Navigator.maybePop(context),
            )
          : null,
      title: subtitle == null || subtitle!.isEmpty
          ? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
      actions: defaultActions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

/// صف قيد/عملية في القوائم
class TxRow extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String sub;
  final int amount; // موجب = دائن للأخضر، سالب = مدين أحمر
  final String currency;
  final String? trailing;
  final VoidCallback? onTap;

  const TxRow({super.key, required this.icon, required this.title, required this.sub, required this.amount, this.currency = 'YER', this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isCredit = amount >= 0;
    final IconData iconData = icon is IconData ? icon : SectionHead.iconForEmoji(icon.toString());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(A2Z.rMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isCredit ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (isCredit ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: 0.4)),
              ),
              alignment: Alignment.center,
              child: Icon(iconData, size: 20, color: isCredit ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(sub, style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isCredit ? '+' : '-'}${Money.fmt(amount.abs())}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: isCredit ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                    fontFamily: 'A2Z',
                  ),
                ),
                if (trailing != null) Text(trailing!, style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String orderStatusTone(String status) {
  switch (status) {
    case OrderStatus.pending:
      return 'warn';
    case OrderStatus.confirmed:
      return 'info';
    case OrderStatus.inDelivery:
      return 'info';
    case OrderStatus.delivered:
      return 'ok';
    default:
      return 'bad';
  }
}

// ============================================================
// زر تبديل البوابة الواضح — إصلاح طلب المستخدم:
// عند تسجيل دخول تاجر/كاشير/كابتن يظهر زر بارز دائم في الرأس
// يفتح قائمة بواباته للانتقال الفوري بين لوحة العمل والمحفظة الشخصية
// (بدل البحث في قوائم "المزيد" المدفونة)
// ============================================================
class A2ZPortals {
  A2ZPortals._();

  static const Map<String, Map<String, dynamic>> meta = {
    'client': {'title': 'محفظتي', 'short': 'المحفظة', 'icon': Icons.account_balance_wallet_rounded, 'sub': 'الرصيد، الذهب، التحويل، الفواتير'},
    'merchant': {'title': 'لوحة التاجر', 'short': 'التاجر', 'icon': Icons.storefront_rounded, 'sub': 'الطلبات، المنتجات، الموردين'},
    'pos': {'title': 'نقطة البيع', 'short': 'نقطة البيع', 'icon': Icons.point_of_sale_rounded, 'sub': 'المبيعات السريعة والباركود'},
    'driver': {'title': 'بوابة الكابتن', 'short': 'الكابتن', 'icon': Icons.two_wheeler_rounded, 'sub': 'توصيل الطلبات وتأكيد التسليم'},
    'agent': {'title': 'بوابة الوكيل', 'short': 'الوكيل', 'icon': Icons.local_atm_rounded, 'sub': 'التغذية والاسترداد والتسويات'},
    // v16.48 (طلب العميل 02/01): بوابة مالك شبكة الواي فاي / غرفة التوصيل —
    // تظهر فقط لمن له تسجيل معتمد من الإدارة (availablePortals في AppState).
    'provider': {'title': 'لوحة المزود', 'short': 'المزود', 'icon': Icons.hub_rounded, 'sub': 'مساحة عمل الشبكة أو غرفة التوصيل'},
    'admin': {'title': 'لوحة الإدارة', 'short': 'الإدارة', 'icon': Icons.admin_panel_settings_rounded, 'sub': 'المطابقة والرقابة والامتثال'},
    // v16.51: لوحات إدارة الغرف — شبكة واي فاي وشركة توصيل
    'network': {'title': 'لوحة مدير الشبكة', 'short': 'الشبكة', 'icon': Icons.wifi_rounded, 'sub': 'شبكتك ونقاطها واشتراكاتها'},
    'delivery': {'title': 'لوحة شركة التوصيل', 'short': 'شركة التوصيل', 'icon': Icons.local_shipping_rounded, 'sub': 'مكاتب التوصيل والكباتن والمهام'},
  };
}

class PortalSwitchPill extends StatelessWidget {
  const PortalSwitchPill({super.key});

  /// فتح نافذة تبديل البوابات من أي مكان خارجي (للاستخدام في قوائم المزيد)
  void openPortalSheet(BuildContext context) {
    final app = context.read<AppState>();
    _openPortalSheet(context, app);
  }

  void _openPortalSheet(BuildContext context, AppState app) {
    // v15.4.2: عقد الورقة الموحد — isScrollControlled + A2ZSheetBody
    // (سقف 92% + تمرير داخلي + منطقة آمنة) — كان المحتوى يُقص عند تجاوز نصف الشاشة
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: app.isNight ? A2Z.nightCard : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return A2ZSheetBody(
          scrollPaddingHorizontal: 16,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        gradient: A2Z.brandGradient,
                        borderRadius: BorderRadius.all(Radius.circular(10)),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.swap_horiz_rounded, size: 19, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'بواباتك — اختر لوحة العمل',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...app.availablePortals.map((p) {
                  final meta = A2ZPortals.meta[p] ?? {'title': p, 'icon': Icons.apps_rounded, 'sub': ''};
                  final isCurrent = app.activePortal == p;
                  final IconData icon = meta['icon'] as IconData? ?? Icons.apps_rounded;
                  final String title = meta['title'] as String? ?? p;
                  final String sub = meta['sub'] as String? ?? '';
                  final bool dark = app.isNight;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? A2Z.primary.withValues(alpha: dark ? 0.30 : 0.12)
                          : (dark ? A2Z.nightCard2 : A2Z.royalSoft),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isCurrent ? A2Z.primary : (dark ? A2Z.nightBorder : A2Z.lineOf(context)),
                        width: isCurrent ? 1.6 : 1,
                      ),
                    ),
                    child: ListTile(
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        if (!isCurrent) app.setPortal(p);
                      },
                      leading: Icon(icon, color: isCurrent ? A2Z.primary : (dark ? const Color(0xFF90CAF9) : A2Z.gradB)),
                      title: Text(
                        title + (isCurrent ? ' — الحالية' : ''),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                          color: dark ? const Color(0xFFEAF1FB) : A2Z.inkOf(context),
                        ),
                      ),
                      subtitle: sub.isEmpty
                          ? null
                          : Text(
                              sub,
                              style: TextStyle(
                                fontSize: 11,
                                color: dark ? const Color(0xFF8FA3C0) : A2Z.ink3Of(context),
                              ),
                            ),
                      trailing: isCurrent
                          ? Icon(Icons.check_circle_rounded, color: A2Z.okOf(context))
                          // RTL: السهم لليسار يدل على التقدم للأمام في الواجهة العربية
                          : const Icon(Icons.chevron_right_rounded, size: 18),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // v16.46.3 (PERF-ROLES): يشاهد «البوابة التالية» فقط (سلسلة أو null) بدل
    // كل حالة التطبيق — مساواة القيم تمنع إعادة البناء عند كل notify.
    final String? next = context.select<AppState, String?>((AppState a) {
      final List<String> portals = a.availablePortals;
      if (portals.length <= 1) return null;
      for (final String p in portals) {
        if (p != a.activePortal) return p;
      }
      return null;
    });
    // بوابة واحدة فقط → الزر مخفي (لا عناصر شكلية)
    if (next == null) return const SizedBox.shrink();
    final AppState app = context.read<AppState>();
    final meta = A2ZPortals.meta[next] ?? {'title': next};
    // التسمية القصيرة تضمن ظهور الزر كاملاً في كل الرؤوس دون قصّ
    final String nextTitle =
        (meta['short'] as String?) ?? (meta['title'] as String? ?? next);

    return Semantics(
      button: true,
      label: 'تبديل البوابة',
      child: GestureDetector(
        onTap: () => _openPortalSheet(context, app),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            // توحيد الهوية: زر تبديل البوابات بألوان العلامة الرسمية (أزرق ملكي)
            // بدل الذهبي المشتت — يتطابق مع باقي التطبيق في الوضعين الفاتح والليلي.
            gradient: A2Z.brandGradient,
            borderRadius: BorderRadius.circular(A2Z.rMd),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1),
            boxShadow: A2ZShadow.card(context),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.swap_horiz_rounded, size: 17, color: Colors.white),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  nextTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// الرأس الفاخر الذهبي (Next.js Header)
// [إشعارات + قائمة ☰] | شعار A2Z الذهبي | [الإعدادات + الثيم ☀️/🌙]
// ============================================================
class A2ZHeader extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback? onMenu;
  final VoidCallback onNotifications;
  final int unreadCount;
  final VoidCallback? onThemeToggle;
  final bool isNight;
  /// v16.5 (REQ العميل): الإعدادات مكان جرس الإشعارات والإشعارات يرجع جنبه —
  /// زر الترس يفتح صفحة الإعدادات كاملة (اللغة داخلها) بدل تبويب سفلي
  final VoidCallback? onSettings;
  final Widget? leading;

  const A2ZHeader({
    super.key,
    this.onMenu,
    required this.onNotifications,
    this.unreadCount = 0,
    this.onThemeToggle,
    this.isNight = false,
    this.onSettings,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: isNight
            ? const LinearGradient(
                colors: [Color(0xFF061426), Color(0xFF0A192F), A2Z.nightCard],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              )
            : const LinearGradient(
                colors: [A2Z.gradC, A2Z.gradB, A2Z.primary],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
        border: Border(
          bottom: BorderSide(
            color: Colors.white.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
        boxShadow: A2ZShadow.card(context),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // يمين في RTL: إشعارات + قائمة ☰ (أهداف لمس ≥ 44dp مع tooltip)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: 8),
                  ],
                  IconButton(
                    tooltip: 'الإشعارات',
                    onPressed: onNotifications,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2Z.rMd)),
                    ),
                    icon: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 22),
                        if (unreadCount > 0)
                          Positioned(
                            top: -8,
                            right: -8,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: A2Z.destructive,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                              child: Text(
                                '$unreadCount',
                                style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w600),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // v16.5: زر الإعدادات بجانب الإشعارات — مكان جرس الإشعارات والإشعارات جنبه
                  if (onSettings != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'الإعدادات',
                      onPressed: onSettings,
                      style: IconButton.styleFrom(
                        fixedSize: const Size(44, 44),
                        padding: EdgeInsets.zero,
                        backgroundColor: Colors.white.withValues(alpha: 0.15),
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2Z.rMd)),
                      ),
                      icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 22),
                    ),
                  ],
                  const SizedBox(width: 8),
                  // زر القائمة يظهر فقط عند تمرير onMenu (بعض الشاشات بلا قائمة جانبية)
                  if (onMenu != null)
                    IconButton(
                      tooltip: 'القائمة',
                      onPressed: onMenu,
                      style: IconButton.styleFrom(
                        fixedSize: const Size(44, 44),
                        padding: EdgeInsets.zero,
                        backgroundColor: Colors.white.withValues(alpha: 0.15),
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2Z.rMd)),
                      ),
                      icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 22),
                    ),
                ],
              ),

              // المنتصف: شعار A2Z فقط — v16.9.12 (REQ العميل):
              // «النص الذي يظهر تحت الاب بار الرئيسية وعندما ننتقل للأنشطة
              // يظهر الأنشطة وفي السوق يظهر السوق احذفه» — حُذفت شريحة
              // العنوان المتغيرة نهائياً، الشعار وحده في المنتصف
              Expanded(
                child: Center(
                  child: ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [Colors.white, A2Z.royalSoft, Color(0xFF90CAF9)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ).createShader(bounds),
                    child: const Text(
                      'A2Z',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        fontWeight: FontWeight.w600,
                        fontStyle: FontStyle.italic,
                        letterSpacing: 3,
                        fontFamily: 'A2Z',
                      ),
                    ),
                  ),
                ),
              ),

              // يسار في RTL: الثيم
              // v16.9.11 (REQ العميل): «التبديل الى فوق الى نقطه البيع مفروض
              // ماتضهر الا بالشريط السفلي في الشاشه الاولى فقط» — حُذفت
              // حبة تبديل البوابات من رأس بوابة العميل؛ الدخول للنشاط/نقطة
              // البيع أصبح من الزر الرابع في الشريط السفلي للشاشة الأولى
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: isNight ? 'الوضع الفاتح' : 'الوضع الليلي',
                    onPressed: onThemeToggle,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2Z.rMd)),
                    ),
                    icon: Icon(
                      isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                      color: isNight ? A2Z.gold : Colors.white, // v16.42: ذهب الهوية ليلياً بدل كهرمان دخيل
                      size: 20,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(62);
}

// ============================================================
// القائمة الجانبية (Next.js Side Drawer)
// ============================================================
class A2ZSideDrawer extends StatelessWidget {
  final String userName;
  final String userPhone;
  final String userRole;
  final String userAvatar;
  final bool isVerified;
  final String currentPortal;
  final List<String> availablePortals;
  final ValueChanged<String>? onSelectPortal;
  final ValueChanged<String> onNavigate;
  final VoidCallback onLogout;

  const A2ZSideDrawer({
    super.key,
    required this.userName,
    required this.userPhone,
    required this.userRole,
    required this.userAvatar,
    required this.isVerified,
    required this.currentPortal,
    this.availablePortals = const ['client'],
    this.onSelectPortal,
    required this.onNavigate,
    required this.onLogout,
  });

  static const _portalMeta = {
    'client': {'title': 'محفظتي الشخصية', 'icon': Icons.account_balance_wallet_rounded, 'sub': 'رصيد، ذهب، تحويل، فواتير'},
    'merchant': {'title': 'بوابة التاجر', 'icon': Icons.storefront_rounded, 'sub': 'الطلبات، المنتجات، الموردين'},
    'pos': {'title': 'نقطة البيع الكاشير', 'icon': Icons.point_of_sale_rounded, 'sub': 'المبيعات السريعة والباركود'},
    'driver': {'title': 'بوابة الكابتن', 'icon': Icons.two_wheeler_rounded, 'sub': 'توصيل الطلبات وتأكيد التسليم'},
    'admin': {'title': 'الإدارة والرقابة', 'icon': Icons.admin_panel_settings_rounded, 'sub': 'مطابقة الحسابات والامتثال'},
    'agent': {'title': 'محفظة الوكيل', 'icon': Icons.local_atm_rounded, 'sub': 'تغذية المستخدمين • استرداد • تسويات'},
  };

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: A2Z.navyDark,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ترويسة المستخدم الفاخرة
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF0D2552),
                border: Border(bottom: BorderSide(color: const Color(0xFF1E3A8A).withValues(alpha: 0.5))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: A2Z.nightCard2,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF90CAF9), width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.person_rounded, size: 28, color: Color(0xFF90CAF9)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(userName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                        const SizedBox(height: 3),
                        Text(userPhone, style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 12, fontFamily: 'A2Z')),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: isVerified ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isVerified ? '✓ موثق' : 'غير موثق',
                                style: TextStyle(color: isVerified ? A2Z.okOf(context) : A2Z.warnOf(context), fontSize: 10, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.location_on_rounded, size: 11, color: Colors.white.withValues(alpha: 0.7)),
                                const SizedBox(width: 2),
                                Text('YE', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // قائمة التنقل
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                children: [
                  if (availablePortals.length > 1) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text('بواباتك — اختر البوابة', style: TextStyle(color: const Color(0xFF90CAF9).withValues(alpha: 0.9), fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                    ...availablePortals.map((p) {
                      final meta = _portalMeta[p] ?? {'title': p, 'icon': Icons.apps_rounded, 'sub': ''};
                      final isCurrent = currentPortal == p;
                      final IconData portalIcon = meta['icon'] as IconData? ?? Icons.apps_rounded;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: isCurrent ? A2Z.primary.withValues(alpha: 0.25) : A2Z.nightCard,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isCurrent ? const Color(0xFF64B5F6) : const Color(0xFF1E3A8A)),
                        ),
                        child: ListTile(
                          dense: true,
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isCurrent ? A2Z.primary.withValues(alpha: 0.3) : Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Icon(portalIcon, color: isCurrent ? const Color(0xFF64B5F6) : Colors.white70, size: 20),
                          ),
                          title: Text(meta['title']! as String, style: TextStyle(color: isCurrent ? const Color(0xFF90CAF9) : Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5)),
                          subtitle: Text(meta['sub']! as String, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 10.5)),
                          trailing: isCurrent ? const Icon(Icons.check_circle, color: Color(0xFF64B5F6), size: 18) : const Icon(Icons.arrow_forward_ios, color: Colors.white24, size: 12),
                          onTap: () => onSelectPortal?.call(p),
                        ),
                      );
                    }),
                    const Divider(color: Color(0xFF1E3A8A), height: 20),
                  ],
                  _DrawerItem(icon: Icons.person_rounded, title: 'حسابي والتوثيق', sub: 'بياناتك والحدود', onTap: () => onNavigate('account')),
                  _DrawerItem(icon: Icons.workspace_premium_rounded, title: 'الذهب والفضة', sub: 'خزنتك الآمنة بالغرام الخالص', onTap: () => onNavigate('metals')),
                  _DrawerItem(icon: Icons.family_restroom_rounded, title: 'الحساب العائلي', sub: 'أفراد عائلتك والتمويل المشترك', onTap: () => onNavigate('family')),
                  _DrawerItem(icon: Icons.receipt_long_rounded, title: 'سداد الفواتير', sub: 'واي فاي، كهرباء، مياه، ألعاب', onTap: () => onNavigate('bills')),
                  _DrawerItem(icon: Icons.menu_book_rounded, title: 'سجل القيود المالي', sub: 'كل قيد موثق ومدين ودائن', onTap: () => onNavigate('ledger')),
                  // v16.21 (قاعدة العميل): النقاط لا تُستبدل نقداً — وصف الدرج يتطابق مع سياسة القفل
                  _DrawerItem(icon: Icons.card_giftcard_rounded, title: 'مكافآتي وإحالاتي', sub: 'النقاط والقسائم — داخل المنصة', onTap: () => onNavigate('rewards')),
                  _DrawerItem(icon: Icons.fact_check_rounded, title: 'موافقاتي', sub: 'طلبات الاسترداد بانتظار قرارك', onTap: () => onNavigate('consents')),
                  _DrawerItem(icon: Icons.lock_open_rounded, title: 'تفويض نقطة البيع POS', sub: 'رمز سري مؤقت للدفع للكاشير', onTap: () => onNavigate('posauth')),
                ],
              ),
            ),

            // تسجيل الخروج
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF1E3A8A))),
              ),
              child: OutlinedButton.icon(
                onPressed: onLogout,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFEF5350),
                  side: const BorderSide(color: Color(0xFFEF5350)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('تسجيل الخروج', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  const _DrawerItem({required this.icon, required this.title, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final IconData iconData = icon is IconData ? icon : SectionHead.iconForEmoji(icon.toString());
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: A2Z.nightCard2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF1E3A8A)),
        ),
        alignment: Alignment.center,
        child: Icon(iconData, size: 18, color: const Color(0xFF90CAF9)),
      ),
      title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5)),
      subtitle: Text(sub, style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11)),
      trailing: const Icon(Icons.arrow_forward_rounded, color: Color(0xFF90CAF9), size: 16), // في RTL يشير يساراً = «اذهب»
    );
  }
}

// ============================================================
// رأس الصفحة الفرعية مع زر الرجوع (SubPageHeader)
// مطابقة لطلب العميل الحرفي: زر عودة + عنوان واضح + إخفاء الناف السفلي
// ============================================================
class SubPageHeader extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String? sub;
  final VoidCallback onBack;

  const SubPageHeader({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final IconData iconData = icon is IconData ? icon : SectionHead.iconForEmoji(icon.toString());
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          // زر رجوع حقيقي (IconButton) بهدف لمس 44dp + tooltip — بدل GestureDetector شفاف
          IconButton.filledTonal(
            tooltip: 'رجوع',
            onPressed: onBack,
            style: IconButton.styleFrom(
              fixedSize: const Size(44, 44),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            // arrow_back يُعكس تلقائياً في RTL ليشير إلى اليمين (اتجاه الرجوع)
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(iconData, size: 20, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (sub != null && sub!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(sub!, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شريط التنقل السفلي الفاخر (3 أزرار حصرية للعميل كما في Next.js)
// الرئيسية | السوق | الأنشطة
// ============================================================
class A2ZBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  /// v16.9.11 (REQ العميل): «شوف الشريط السفلي في الشاشة الاولى نفس ماهي الان
  /// لكن تقدر تضيف خيار انضم بنشاطك او دخول الى نشاطك وتكون ك اختصار» +
  /// «يكون اربعه ازرار في البتم نفجيشن بار وليس ثلاثة» — الزر الرابع
  /// انضم بنشاطك (بلا أدوار) / دخول نشاطك (معها) داخل الشريط نفسه —
  /// وحُذف الزران اللتان كانتا فوق الشريط (نقطة البيع + انضم بنشاطك)
  final String? activityLabel;
  final IconData? activityIcon;
  final IconData? activityActiveIcon;
  final VoidCallback? onActivityTap;

  const A2ZBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.activityLabel,
    this.activityIcon,
    this.activityActiveIcon,
    this.onActivityTap,
  });

  @override
  Widget build(BuildContext context) {
    // v15.4: شريط التنقل الفاخر الموحد (Premium Floating Dock) — واعٍ بالثيم
    // نفس التصميم في كل البوابات: مؤشر منزلق متوهج + زجاجية + اهتزاز لمسي
    // v16.5 (REQ العميل): 3 تبويبات — الرئيسية • السوق • الأنشطة
    // v16.9.11 (REQ العميل): + الزر الرابع اختصار النشاط (انضم/دخول بنشاطك)
    final hasActivity = onActivityTap != null;
    return PremiumNavBar(
      currentIndex: currentIndex,
      onTap: (i) {
        // الزر الرابع إجراء (ليس تبويباً) — يفتح النشاط أو تدفق الانضمام
        if (i == 3 && hasActivity) {
          onActivityTap!();
          return;
        }
        onTap(i);
      },
      destinations: [
        ...const [
          // v16.50 (طلب العميل): الأنشطة أولاً ثم الرئيسية ثم السوق —
          // بنفس ترتيب صفحات البوابة
          PremiumNavDestination(
            icon: Icons.receipt_long_outlined,
            activeIcon: Icons.receipt_long_rounded,
            label: 'الأنشطة',
          ),
          PremiumNavDestination(
            icon: Icons.account_balance_wallet_outlined,
            activeIcon: Icons.account_balance_wallet_rounded,
            label: 'الرئيسية',
          ),
          PremiumNavDestination(
            icon: Icons.storefront_outlined,
            activeIcon: Icons.storefront_rounded,
            label: 'السوق',
          ),
        ],
        if (hasActivity)
          PremiumNavDestination(
            icon: activityIcon ?? Icons.storefront_outlined,
            activeIcon: activityActiveIcon ?? activityIcon ?? Icons.storefront_rounded,
            label: activityLabel ?? 'نشاطك',
          ),
      ],
    );
  }
}

// ============================================================
// v16.9.11 (REQ العميل): شريط الإجراءات الموحد لكل واجهة — نفس تصميم
// شريط الرئيسية (Premium Floating Dock) تماماً لكن بمحتوى الواجهة
// وبلا مؤشر تحديد (كل العناصر إجراءات). بهذا يكون كل البتم نفجيشن بار
// في التطبيق نوعاً واحداً احترافياً بمحتوى مختلف لكل واجهة:
//  • الأنشطة: السجل المالي • المعادن • المكافآت • حسابي
//  • السوق: السلة (بشارة) • سجل التسوق • المفضلة • المكافآت • الفئات
// ============================================================
class A2ZScreenBar extends StatelessWidget {
  final List<PremiumNavDestination> items;
  final List<VoidCallback> actions;

  const A2ZScreenBar({super.key, required this.items, required this.actions});

  @override
  Widget build(BuildContext context) {
    assert(items.length == actions.length);
    return PremiumNavBar(
      // بلا مؤشر تحديد — كل العناصر إجراءات (التصميم نفسه حرفياً)
      currentIndex: -1,
      showIndicator: false,
      onTap: (i) {
        if (i >= 0 && i < actions.length) actions[i]();
      },
      destinations: items,
    );
  }
}

// ============================================================
// كود QR حقيقي قابل للمسح (qr_flutter) — نفس الواجهة العامة QrVisual(text, size)
// كان الراسم السابق شبكة زخرفية غير قابلة للمسح (hash عشوائي)
// ============================================================
class QrVisual extends StatelessWidget {
  final String text;
  final double size;

  const QrVisual({super.key, required this.text, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        // خلفية بيضاء ثابتة عمداً: تباين القراءة للماسح الضوئي
        color: Colors.white,
        borderRadius: BorderRadius.circular(A2Z.rSm),
        border: Border.all(color: A2Z.primaryOf(context), width: 1.5),
      ),
      child: QrImageView(
        data: text,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: A2Z.navyDark,
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.square,
          color: A2Z.navyDark,
        ),
        semanticsLabel: 'رمز الدفع QR',
      ),
    );
  }
}

/// عرض نافذة كود الدفع السريع QR للعميل (ديناميكي دوّار مع عداد لمنع الاحتيال)
void showQrPaymentDialog(BuildContext context, {required String phone, required String name}) {
  showDialog(
    context: context,
    builder: (ctx) => _DynamicQrDialog(phone: phone, name: name),
  );
}

class _DynamicQrDialog extends StatefulWidget {
  final String phone;
  final String name;
  const _DynamicQrDialog({required this.phone, required this.name});

  @override
  State<_DynamicQrDialog> createState() => _DynamicQrDialogState();
}

class _DynamicQrDialogState extends State<_DynamicQrDialog> {
  late Timer _timer;
  int _secondsLeft = 30;
  late String _nonce;

  @override
  void initState() {
    super.initState();
    _refreshNonce();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (_secondsLeft <= 1) {
          _secondsLeft = 30;
          _refreshNonce();
        } else {
          _secondsLeft--;
        }
      });
    });
  }

  void _refreshNonce() {
    _nonce = (100000 + (DateTime.now().millisecondsSinceEpoch % 900000)).toString();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final code = 'A2Z-${widget.phone.length > 6 ? widget.phone.substring(widget.phone.length - 6) : widget.phone}';
    final payload = '{"t":"A2Z-PAY","phone":"${widget.phone}","nonce":"$_nonce"}';

    return AlertDialog(
      // العنوان والعداد داخل Flexible: على الشاشات الضيقة أو مع تكبير خط
      // النظام كان الصفّان يتجاوزان حدّ النافذة أفقياً (تدقيق v16.19)
      title: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shield_outlined, color: A2Z.primary, size: 22),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'رمز الدفع الديناميكي الآمن',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.primary, width: 2),
              boxShadow: A2ZShadow.raised(context),
            ),
            child: QrVisual(text: payload, size: 160),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  value: _secondsLeft / 30.0,
                  strokeWidth: 2.5,
                  color: cs.primary,
                  backgroundColor: A2Z.lineOf(context),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'يتجدد الرمز خلال $_secondsLeft ثانية لمنع الاحتيال',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(code, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18, color: A2Z.primary, letterSpacing: 2, fontFamily: 'A2Z')),
          const SizedBox(height: 4),
          Text(widget.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 8),
          Text('امسح هذا الرمز في أي نقطة بيع A2Z للدفع الفوري والمحمي من محفظتك.', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5), textAlign: TextAlign.center),
        ],
      ),
      actions: [
        Center(child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))),
      ],
    );
  }
}


// بطاقة خطأ موحدة بزر إعادة المحاولة (متطلب تدقيق الحالات: Error State مرئي)
// تُستخدم مع FutureBuilder بعد تصفير الـfuture المخزن لتجنب دوّار التحميل الأبدي
class ErrorRetryCard extends StatelessWidget {
  final String label;
  final Object? error;
  final VoidCallback onRetry;
  const ErrorRetryCard({super.key, this.label = 'تعذر تحميل البيانات', this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 48, color: cs.error),
            const SizedBox(height: 12),
            Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: cs.onSurface)),
            if (error != null) ...[
              const SizedBox(height: 6),
              Text('$error', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

/// v16.21 (تقرير اختبار UI): تحديد النص كاملاً عند الضغط على حقل رقمي مُعبأ
/// مسبقاً — الكتابة تستبدل بدل أن تُلحق بالنهاية (سلوك النماذج المألوف)
void selectAllOnTap(TextEditingController c) {
  if (c.text.isNotEmpty) {
    c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
  }
}
