import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import 'server_market_view.dart' show serverRows;

/// Unlike local merchant-to-customer refunds, this existing server contract
/// collects an exact amount from the customer. Never present it as a refund.
class ServerConsentView extends StatefulWidget {
  const ServerConsentView({super.key});
  @override
  State<ServerConsentView> createState()=>_ServerConsentViewState();
}
class _ServerConsentViewState extends State<ServerConsentView> {
  List<Map<String,dynamic>> rows=[];
  bool busy=false;
  String? error,notice;
  int? account;
  bool get valid=>mounted&&account!=null&&context.read<AppState>().me?.id==account;
  @override
  void initState(){
    super.initState();
    account=context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)run(load);});
  }
  Future<void> run(Future<void> Function() fn) async {
    if(!valid||busy)return;
    setState(()=>busy=true);
    setState(() => error=null);
    try{await fn();}catch(e){if(valid)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> load() async {
    final res=await ApiClient.instance.get('/consent/pending');
    if(valid)setState(()=>rows=serverRows(res['consents']));
  }
  Future<void> decide(Map<String,dynamic> r,bool approve) async {
    if(!valid||busy)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title:Text(approve?'تأكيد خصم من محفظتك':'رفض التحصيل'),
      content:Text(approve?'سيُخصم ${r['amount']} ${r['currency']} من جيبك بنفس العملة لصالح ${r['merchantName']}. هذه ليست إعادة مبلغ إلى محفظتك.':'لن يُخصم أي مبلغ.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('رجوع')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد'))]));
    if(yes!=true||!valid)return;
    await run(()async{
      final res=await ApiClient.instance.post('/consent/resolve-refund',data:{'consentId':r['id'],'approve':approve});
      if(!valid)return;
      if(approve&&res['approved']!=true||!approve&&res['rejected']!=true)throw Exception('لم تصل نتيجة مؤكدة — حدّث القائمة');
      setState(()=>notice=approve?'تم اعتماد التحصيل':'تم رفض الطلب');
      await load();
    });
  }
  @override
  Widget build(BuildContext context){
    if(context.watch<AppState>().me?.id!=account||account==null)return const Scaffold(body:Center(child:Text('انتهت جلسة الحساب')));
    return ServerPage(
      title: 'طلبات التحصيل المتصلة',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                if (notice != null) ServerNotice(message: notice!, error: false),
                const SizedBox(height: 4),
                const ServerSectionHeader(
                  title: 'طلبات التحصيل',
                  icon: Icons.policy_outlined,
                  subtitle: 'خصم من محفظتك لصالح التاجر — ليست إعادة مبلغ إليك',
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty && !busy)
                  const ServerEmpty(
                    title: 'لا توجد طلبات تحصيل معلقة',
                    sub: 'عندما يطلب تاجر تحصيلاً من محفظتك سيظهر هنا لاعتماده أو رفضه',
                    icon: Icons.task_alt_rounded,
                  ),
                for (final r in rows)
                  ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${r['merchantName'] ?? 'التاجر'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${r['amount']} ${r['currency']}',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 22,
                            color: A2Z.goldDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'خصم من محفظتك لصالح التاجر',
                          style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                        ),
                        if (r['note'] != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${r['note']}',
                            style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.4),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: busy || r['direction'] != 'CUSTOMER_TO_MERCHANT' ? null : () => decide(r, true),
                              icon: const Icon(Icons.check_rounded, size: 18),
                              style: FilledButton.styleFrom(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                              ),
                              label: const Text('موافقة على الخصم', style: TextStyle(fontWeight: FontWeight.w900)),
                            ),
                            OutlinedButton.icon(
                              onPressed: busy ? null : () => decide(r, false),
                              icon: const Icon(Icons.close_rounded, size: 18),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                              ),
                              label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
