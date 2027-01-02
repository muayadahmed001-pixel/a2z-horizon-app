// ============================================================
// A2Z HORIZON — مزيد من الخدمات (v16.52 طلب العميل)
// كل الخدمات الخادمية الإضافية انتقلت هنا من الرئيسية حتى تبقى
// الرئيسية للأساسيات فقط — مجمّعة في أربع فئات واضحة.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_page_scaffold.dart';
import 'bills_hub_view.dart';
import 'family_server_view.dart';
import 'recurring_payments_view.dart';
import 'split_bill_server_view.dart';
import 'escrow_server_view.dart';
import 'disputes_server_view.dart';
import 'cash_code_server_view.dart';
import 'auth_sessions_view.dart';
import 'deposit_intents_view.dart';
import 'p2p_exchange_view.dart';
import 'store_chat_server_view.dart';
import 'voucher_claim_view.dart';
import '../registry/registry_portal.dart';
import '../registry/wifi_buyer_view.dart';
import '../pos/market_live_ads_view.dart';
import '../pos/market_sections_view.dart';

class CustomerMoreServicesView extends StatelessWidget {
  const CustomerMoreServicesView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final hasServer = app.hasServerSession;
    return A2ZPageScaffold(
      appBar: A2ZAppBar(title: 'مزيد من الخدمات'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // لافتة توضيحية: هذه الخدمات تعمل عبر الخادم
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hasServer
                  ? A2Z.okSoftOf(context)
                  : A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hasServer
                    ? A2Z.okOf(context).withValues(alpha: 0.35)
                    : A2Z.warnOf(context).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  hasServer
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_off_rounded,
                  color: hasServer ? A2Z.okOf(context) : A2Z.warnOf(context),
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasServer
                        ? 'جلسة الخادم نشطة — كل الخدمات التالية تعمل الآن بشكل كامل عبر المنصة'
                        : 'هذه الخدمات تعمل عبر الخادم — فعّل جلسة الخادم من الإعدادات لتعمل معك بالكامل',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                      color: A2Z.inkSoftOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _group(
            context,
            icon: Icons.receipt_long_rounded,
            title: 'الفواتير والعائلة',
            items: [
              _Svc(Icons.receipt_long_outlined, 'فواتير الخدمات', 'مزودون وسداد', const BillsHubView()),
              _Svc(Icons.savings_rounded, 'جيوب العائلة', 'مجموعات وسحب', const FamilyServerView()),
              _Svc(Icons.event_repeat_rounded, 'الدفعات الدورية', 'جدولة وتشغيل', const RecurringPaymentsView()),
              _Svc(Icons.call_split_rounded, 'تقسيم الفواتير', 'مشاركة وتحصيل', const SplitBillServerView()),
            ],
          ),
          _group(
            context,
            icon: Icons.shield_rounded,
            title: 'الأمان والضمان',
            items: [
              _Svc(Icons.verified_user_rounded, 'الضمان المالي', 'حجز وتحرير', const EscrowServerView()),
              _Svc(Icons.gavel_rounded, 'النزاعات', 'فتح ومتابعة', const DisputesServerView()),
              _Svc(Icons.qr_code_rounded, 'رمز الاسترداد النقدي', 'حجز ومعاينة', const CashCodeServerView()),
              _Svc(Icons.devices_rounded, 'الجلسات والأمان', 'أجهزة وإغلاق', const AuthSessionsView()),
              _Svc(Icons.savings_outlined, 'نوايا الإيداع', 'مطابقة وتأكيد', const DepositIntentsView()),
            ],
          ),
          _group(
            context,
            icon: Icons.currency_exchange_rounded,
            title: 'التحويل والقسائم',
            items: [
              _Svc(Icons.swap_horiz_rounded, 'تحويل وعرض الصرف', 'P2P واقتباس', const P2pExchangeView()),
              _Svc(Icons.redeem_rounded, 'استبدال القسائم', 'مطالبة بكود', const VoucherClaimView()),
              _Svc(Icons.wifi_rounded, 'بطاقات الواي فاي', 'استعراض ومراجعة', const WifiBuyerView()),
            ],
          ),
          _group(
            context,
            icon: Icons.storefront_rounded,
            title: 'السوق والمزودون',
            items: [
              _Svc(Icons.chat_bubble_outline_rounded, 'محادثة المتاجر', 'تواصل وخصومات', const StoreChatServerView()),
              _Svc(Icons.dashboard_customize_rounded, 'لوحة المزودين', 'شبكات وتوصيل', const RegistryPortalView()),
              _Svc(Icons.campaign_rounded, 'إعلانات السوق', 'العروض الممولة', const MarketLiveAdsView()),
              _Svc(Icons.category_rounded, 'أقسام المتاجر', 'تصفح الأقسام', const MarketSectionsView()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _group(BuildContext context,
      {required IconData icon, required String title, required List<_Svc> items}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Icon(icon, size: 17, color: A2Z.primaryOf(context)),
              const SizedBox(width: 6),
              Text(title,
                  style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: A2Z.inkOf(context))),
            ],
          ),
        ),
        ...items.map((s) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(s.icon, color: A2Z.primaryOf(context), size: 20),
                ),
                title: Text(s.label,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                subtitle: Text(s.sub, style: const TextStyle(fontSize: 11)),
                trailing: Icon(Icons.chevron_left_rounded,
                    color: A2Z.ink3Of(context), size: 20),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => s.view)),
              ),
            )),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _Svc {
  final IconData icon;
  final String label;
  final String sub;
  final Widget view;
  const _Svc(this.icon, this.label, this.sub, this.view);
}
