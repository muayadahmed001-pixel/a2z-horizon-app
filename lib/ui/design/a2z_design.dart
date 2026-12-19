// ============================================================
// A2Z Design Language 2.0 — نقطة الاستيراد الموحدة
//   import 'package:a2z_horizon/ui/design/a2z_design.dart';
// ملاحظة توافق: لا تستورد `ui/common/widgets.dart` و`a2z_design.dart` في
// نفس الملف معاً (كلاهما يصدّر `A2ZAppBar`) — استخدم `hide A2ZAppBar`
// عند الحاجة المؤقتة للقديم والجديد في ملف واحد.
// ============================================================
export '../../core/theme.dart'
    show
        A2Z,
        A2ZSpace,
        A2ZRadius,
        A2ZShadow,
        A2ZBrand,
        A2ZType,
        A2ZMotion,
        A2ZTokens;
export 'a2z_app_bar.dart';
export 'a2z_button.dart';
export 'a2z_card.dart';
export 'a2z_chip.dart';
export 'a2z_dialog.dart';
export 'a2z_feedback.dart';
export 'a2z_money.dart';
export 'a2z_navigation.dart';
export 'a2z_network_banner.dart';
export 'a2z_page_scaffold.dart';
export 'a2z_sheet.dart';
export 'a2z_text_field.dart';
export 'a2z_tiles.dart';
export 'a2z_select_field.dart';
export 'a2z_option_sheet.dart';
export 'foundation.dart';
