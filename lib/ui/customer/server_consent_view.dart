import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../state/app_state.dart';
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
    setState((){busy=true;error=null;});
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
      title:Text(approve?'تأكيد خصم من محفظتك':'رفض التحصيل'),
      content:Text(approve?'سيُخصم ${r['amount']} ${r['currency']} من جيبك بنفس العملة لصالح ${r['merchantName']}. هذه ليست إعادة مبلغ إلى محفظتك.':'لن يُخصم أي مبلغ.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('رجوع')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد'))]));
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
    return Scaffold(appBar:AppBar(title:const Text('طلبات التحصيل المتصلة'),actions:[IconButton(tooltip:'تحديث',onPressed:busy?null:()=>run(load),icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:600),child:ListView(padding:const EdgeInsets.all(16),children:[
        if(busy)const LinearProgressIndicator(),
        if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
        if(notice!=null)Text(notice!),
        if(rows.isEmpty&&!busy)const Center(child:Text('لا توجد طلبات تحصيل معلقة')),
        for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${r['merchantName']??'التاجر'}',style:Theme.of(context).textTheme.titleMedium),
          Text('${r['amount']} ${r['currency']}',style:Theme.of(context).textTheme.headlineSmall),
          const Text('خصم من محفظتك لصالح التاجر'),
          if(r['note']!=null)Text('${r['note']}'),
          const SizedBox(height:12),
          Wrap(spacing:8,children:[FilledButton(onPressed:busy||r['direction']!='CUSTOMER_TO_MERCHANT'?null:()=>decide(r,true),child:const Text('موافقة على الخصم')),OutlinedButton(onPressed:busy?null:()=>decide(r,false),child:const Text('رفض'))])
        ])))
      ])))));
  }
}
