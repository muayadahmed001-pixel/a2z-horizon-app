import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../customer/server_market_view.dart' show serverRows, serverText, serverSelect;

/// Server-authoritative stock. Never writes a local product or silently replays
/// an operation with a different key.
class ServerInventoryView extends StatefulWidget {
  const ServerInventoryView({super.key, this.initialStoreId, this.initialSupply=false});
  final String? initialStoreId;
  final bool initialSupply;
  @override
  State<ServerInventoryView> createState() => _ServerInventoryViewState();
}

class _ServerInventoryViewState extends State<ServerInventoryView> {
  final api = ApiClient.instance;
  List<Map<String,dynamic>> stores=[], products=[], movements=[], supply=[];
  Map<String,dynamic>? pending;
  String? key, store, error, receipt;
  String search='';
  bool busy=false, showSupply=false;
  int? account;
  bool get valid => mounted && account != null && context.read<AppState>().me?.id == account;
  String get storage => 'merchant_inventory_pending_v1_${account ?? 0}';
  @override
  void initState() {
    super.initState();
    account=context.read<AppState>().me?.id;
    showSupply=widget.initialSupply;
    WidgetsBinding.instance.addPostFrameCallback((_) { if(mounted) run(load); });
  }
  Future<void> run(Future<void> Function() fn) async {
    if(!valid || busy) return;
    setState(() {busy=true;error=null;});
    try { await fn(); } catch(e) { if(valid) setState(() => error=e.toString()); }
    finally { if(mounted) setState(() => busy=false); }
  }
  Future<void> load() async {
    final prefs=await SharedPreferences.getInstance();
    final saved=prefs.getString(storage);
    if(saved!=null && valid) {
      final r=jsonDecode(saved) as Map;
      setState((){key=r['key']?.toString();pending=Map<String,dynamic>.from(r['payload'] as Map);});
      await check();
    }
    final res=await api.get('/merchant/my-stores');
    if(!valid) return;
    setState(() {stores=serverRows(res['stores']);store=stores.any((s)=>s['id']==(store??widget.initialStoreId))?store??widget.initialStoreId:stores.firstOrNull?['id']?.toString();});
    if(showSupply) {
      await fetchSupply();
    } else if(store!=null) {
      await fetch(store!);
    }
  }
  Future<void> fetch(String id) async {
    final res=await api.get('/merchant/inventory',queryParameters:{'storeId':id});
    if(valid) setState(() {store=id;products=serverRows(res['products']);movements=serverRows(res['movements']);});
  }
  Future<void> clear() async {
    final prefs=await SharedPreferences.getInstance();
    if(!await prefs.remove(storage)) throw Exception('تعذر حذف مفتاح الاستعادة');
    if(valid) setState(() {key=null;pending=null;});
  }
  Future<void> check() async {
    if(key==null) return;
    final res=await api.get('/merchant/stock-status',queryParameters:{'key':key});
    if(valid && res['found']==true && res['receipt'] is Map) {
      setState(()=>receipt='تم تأكيد الحركة: ${res['receipt']['movementId']}');
      await clear();
      if(store!=null) await fetch(store!);
    }
  }
  Future<void> send() async {
    if(pending==null || key==null) return;
    try {
      final res=await api.post('/merchant/stock-adjust',data:pending,idempotencyKey:key);
      if(!valid) return;
      if(res['movementId']==null) throw Exception('لم يصل إيصال الحركة؛ تحقق من النتيجة');
      setState(()=>receipt='تم تأكيد الحركة: ${res['movementId']}');
      await clear();
      if(store!=null) await fetch(store!);
    } on ApiException catch(e) {
      if(valid && [400,403,404,409].contains(e.statusCode)) {
        await check();
        if(key!=null) await clear();
        if(store!=null) await fetch(store!);
      }
      rethrow;
    }
  }
  Future<void> adjust(Map<String,dynamic> p, Map<String,dynamic>? v) async {
    if(busy || key!=null || !valid) return;
    final ctrl=TextEditingController();
    String reason='RECEIPT';
    final current=(v?['stockSteps']??p['stock']) as int;
    final result=await showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title:Text('${p['name']}${v==null?'':' — ${v['label']}'}',style: const TextStyle(fontWeight: FontWeight.w900)),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('الرصيد الحالي: $current خطوة'),
        const SizedBox(height:12),
        serverSelect(ctx,'نوع الحركة',reason,const {'RECEIPT':'استلام','DAMAGE':'تالف','COUNT':'جرد فعلي','CORRECTION':'تصحيح'},(r)=>change(()=>reason=r??'RECEIPT'),Icons.inventory_2_outlined),
        const SizedBox(height:12),
        TextField(controller:ctrl,keyboardType:const TextInputType.numberWithOptions(signed:true),onChanged:(_)=>change((){}),decoration:InputDecoration(
          filled:true,fillColor:A2Z.softBgOf(ctx),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(A2ZRadius.md),borderSide:BorderSide(color:A2Z.lineOf(ctx).withValues(alpha:0.5))),
          border:OutlineInputBorder(borderRadius:BorderRadius.circular(A2ZRadius.md)),
          labelText:reason=='COUNT'?'الكمية المعدودة':reason=='CORRECTION'?'فرق الكمية (+ أو -)':'عدد الخطوات')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          onPressed: int.tryParse(ctrl.text.trim())==null ? null:() {
          final n=int.parse(ctrl.text.trim());
          if((reason=='COUNT' && n<0)||(['RECEIPT','DAMAGE'].contains(reason)&&n<=0)||(reason=='CORRECTION'&&n==0)) return;
          Navigator.pop(ctx,{'id':p['id'],if(v!=null)'variantId':v['id'],'reason':reason,if(reason=='COUNT') ...{'expectedStock':current,'countedStock':n} else 'delta':reason=='DAMAGE'?-n:n});
        },child:const Text('اعتماد الحركة',style: TextStyle(fontWeight: FontWeight.w900)))],
    )));
    ctrl.dispose();
    if(result==null || !valid) return;
    await run(() async {
      final id=ApiClient.generateIdempotencyKey();
      final prefs=await SharedPreferences.getInstance();
      if(!await prefs.setString(storage,jsonEncode({'key':id,'payload':result}))) throw Exception('تعذر حفظ مفتاح الاستعادة؛ لم يُرسل الطلب');
      if(!valid) return;
      setState(() {key=id;pending=result;receipt=null;});
      await send();
    });
  }
  Future<void> fetchSupply() async {
    final res=await api.get('/merchant/supply-requests');
    if(valid) setState(()=>supply=serverRows(res['requests']));
  }
  Future<void> resolve(Map<String,dynamic> r,bool approve) async {
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title:Text(approve?'اعتماد التوريد المالي':'رفض التوريد المالي',style: const TextStyle(fontWeight: FontWeight.w900)),
      content:Text('${r['amount']} ${r['currency']} — ${r['branchName']}'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('رجوع')),
        FilledButton(
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد',style: TextStyle(fontWeight: FontWeight.w900)))]));
    if(yes!=true || !valid) return;
    await run(() async{
      await api.post('/merchant/resolve-supply',data:{'requestId':r['id'],'approve':approve});
      await fetchSupply();
    });
  }
  // ألوان عرضية فقط — لا تؤثر على أي منطق
  Color _supplyStatusColor(BuildContext context, String? status) {
    if(status=='PENDING_APPROVAL') return A2Z.warnOf(context);
    if(status=='EXECUTED') return A2Z.okOf(context);
    if(status=='REJECTED') return A2Z.destructiveOf(context);
    return A2Z.ink3Of(context);
  }
  Color _deltaColor(BuildContext context, dynamic delta) {
    final d=num.tryParse('${delta ?? ''}') ?? 0;
    if(d>0) return A2Z.okOf(context);
    if(d<0) return A2Z.destructiveOf(context);
    return A2Z.ink3Of(context);
  }
  @override
  Widget build(BuildContext context) {
    if(context.watch<AppState>().me?.id!=account || account==null) return const Scaffold(body:Center(child:Text('انتهت جلسة الحساب')));
    final locked=busy||key!=null;
    return ServerPage(title:'إدارة المخزون والتوريد',actions:[IconButton(tooltip:'تحديث',onPressed:busy?null:()=>run(showSupply?fetchSupply:load),icon:const Icon(Icons.refresh_rounded))],
      body: SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760),child:ListView(padding:const EdgeInsets.fromLTRB(16,16,16,24),children:[
        if(busy) const LinearProgressIndicator(),
        if(error!=null) Semantics(liveRegion:true,child:ServerNotice(message:error!)),
        if(receipt!=null) ServerCard(
          borderColor: A2Z.okOf(context).withValues(alpha:0.4),
          child: Row(children:[
            Icon(Icons.check_circle_outline_rounded,color:A2Z.okOf(context)),
            const SizedBox(width:8),
            Expanded(child:SelectableText(receipt!,style:TextStyle(fontSize:12.5,fontWeight:FontWeight.w800,color:A2Z.inkOf(context),height:1.45))),
          ]),
        ),
        if(key!=null) ServerCard(
          borderColor: A2Z.gold.withValues(alpha:0.6),
          child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Icon(Icons.hourglass_top_rounded,color:A2Z.goldDark),
              const SizedBox(width:8),
              Expanded(child:Text('حركة قيد التحقق. لا تنشئ حركة أخرى حتى استعادة النتيجة.',style:TextStyle(fontSize:12.5,fontWeight:FontWeight.w800,color:A2Z.inkOf(context),height:1.5))),
            ]),
            const SizedBox(height:12),
            ServerSecondaryButton(label:'التحقق من الإيصال',icon:Icons.fact_check_outlined,onPressed:busy?null:()=>run(check)),
            const SizedBox(height:8),
            ServerPrimaryButton(label:'إعادة المحاولة بالمفتاح نفسه',icon:Icons.replay_rounded,onPressed:busy?null:()=>run(send)),
          ]),
        ),
        serverSelect(context,'الإدارة',showSupply?'supply':'stock',const {'stock':'المخزون والجرد','supply':'طلبات التوريد المالي'},locked?null:(v)=>run(()async{setState(()=>showSupply=v=='supply');if(showSupply) await fetchSupply();}),Icons.dashboard_outlined),
        const SizedBox(height:12),
        if(showSupply)...[
          const ServerSectionHeader(title:'طلبات التوريد المالي',icon:Icons.receipt_long_outlined,subtitle:'اعتماد أو رفض طلبات التوريد'),
          const SizedBox(height:10),
          if(supply.isEmpty&&!busy) const ServerEmpty(title:'لا توجد طلبات توريد',icon:Icons.receipt_long_outlined),
          for(final r in supply) ServerCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Container(width:30,height:30,decoration:BoxDecoration(color:A2Z.softBgOf(context),borderRadius:BorderRadius.circular(9)),child:Icon(Icons.account_balance_outlined,size:17,color:A2Z.primaryOf(context))),
              const SizedBox(width:8),
              Expanded(child:Text('${r['branchName']} ← ${r['hqName']}',style:TextStyle(fontWeight:FontWeight.w900,fontSize:15,color:A2Z.inkOf(context)))),
            ]),
            const SizedBox(height:8),
            Text('${r['amount']} ${r['currency']}',style:const TextStyle(fontFamily:'A2Z',fontWeight:FontWeight.w900,fontSize:20,color:A2Z.goldDark)),
            const SizedBox(height:6),
            Container(
              padding:const EdgeInsets.symmetric(horizontal:10,vertical:4),
              decoration:BoxDecoration(color:_supplyStatusColor(context,r['status']).withValues(alpha:0.13),borderRadius:BorderRadius.circular(A2ZRadius.full)),
              child:Text(const {'PENDING_APPROVAL':'بانتظار الموافقة','EXECUTED':'منفذ','REJECTED':'مرفوض'}[r['status']]??'حالة غير معروفة',style:TextStyle(fontSize:11.5,fontWeight:FontWeight.w800,color:_supplyStatusColor(context,r['status']))),
            ),
            if(r['canApprove']==true)...[
              const SizedBox(height:12),
              Wrap(spacing:8,runSpacing:8,children:[
                FilledButton.icon(
                  onPressed:locked?null:()=>resolve(r,true),
                  icon:const Icon(Icons.check_rounded,size:18),
                  style:FilledButton.styleFrom(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(A2ZRadius.md))),
                  label:const Text('اعتماد',style:TextStyle(fontWeight:FontWeight.w900)),
                ),
                OutlinedButton.icon(
                  onPressed:locked?null:()=>resolve(r,false),
                  icon:const Icon(Icons.close_rounded,size:18),
                  style:OutlinedButton.styleFrom(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(A2ZRadius.md))),
                  label:const Text('رفض',style:TextStyle(fontWeight:FontWeight.w800)),
                ),
              ]),
            ],
          ])),
        ] else ...[
          serverSelect(context,'المتجر',store,{for(final s in stores)serverText(s,'id'):serverText(s,'name')},locked?null:(v){if(v!=null)run(()=>fetch(v));},Icons.storefront_outlined),
          const SizedBox(height:12),
          TextField(onChanged:(v)=>setState(()=>search=v),decoration:InputDecoration(
            prefixIcon:const Icon(Icons.search_rounded),
            hintText:'بحث عن صنف',
            filled:true,
            fillColor:A2Z.softBgOf(context),
            enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(A2ZRadius.md),borderSide:BorderSide(color:A2Z.lineOf(context).withValues(alpha:0.5))),
            border:OutlineInputBorder(borderRadius:BorderRadius.circular(A2ZRadius.md)),
          )),
          const SizedBox(height:14),
          const ServerSectionHeader(title:'المخزون والجرد',icon:Icons.inventory_2_outlined,subtitle:'أرصدة الأصناف والتشكيلات في المتجر المحدد'),
          const SizedBox(height:4),
          if(products.isEmpty&&!busy) const ServerEmpty(title:'لا توجد أصناف متصلة',icon:Icons.inventory_2_outlined),
          for(final p in products.where((p)=>serverText(p,'name').toLowerCase().contains(search.toLowerCase())))
            ServerCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                Container(width:30,height:30,decoration:BoxDecoration(color:A2Z.softBgOf(context),borderRadius:BorderRadius.circular(9)),child:Icon(Icons.inventory_2_outlined,size:16,color:A2Z.primaryOf(context))),
                const SizedBox(width:8),
                Expanded(child:Text(serverText(p,'name'),style:TextStyle(fontWeight:FontWeight.w900,fontSize:14,color:A2Z.inkOf(context)))),
                if(serverRows(p['variants']).isEmpty&&['STOCK','PREPARED'].contains(p['stockType']))
                  IconButton(tooltip:'تعديل المخزون',onPressed:locked?null:()=>adjust(p,null),icon:const Icon(Icons.edit_outlined)),
              ]),
              const SizedBox(height:4),
              ServerInfoRow(label:'الكمية الإجمالية',value:'${p['stock']} خطوة',icon:Icons.layers_outlined),
              if(serverRows(p['variants']).isNotEmpty)
                Container(
                  margin:const EdgeInsets.only(top:8),
                  padding:const EdgeInsets.symmetric(horizontal:10,vertical:4),
                  decoration:BoxDecoration(color:A2Z.softBgOf(context),borderRadius:BorderRadius.circular(A2ZRadius.md)),
                  child:Column(children:[
                    for(final v in serverRows(p['variants'])) Row(children:[
                      Expanded(child:ServerInfoRow(label:serverText(v,'label'),value:'${v['stockSteps']} خطوة',icon:Icons.category_outlined)),
                      IconButton(tooltip:'جرد التشكيلة',onPressed:locked?null:()=>adjust(p,v),icon:const Icon(Icons.edit_outlined)),
                    ]),
                  ]),
                ),
            ])),
          const SizedBox(height:16),
          const ServerSectionHeader(title:'أحدث حركات الجرد والتعديل',icon:Icons.history_rounded,subtitle:'التوقيت ورصيد قبل وبعد كل حركة'),
          const SizedBox(height:4),
          if(movements.isEmpty) const ServerEmpty(title:'لا توجد حركات مسجلة',icon:Icons.history_rounded),
          for(final m in movements) ServerCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Icon(Icons.swap_horiz_rounded,size:18,color:A2Z.primaryOf(context)),
              const SizedBox(width:8),
              Expanded(child:Text(products.where((p)=>p['id']==m['productId']).map((p)=>serverText(p,'name')).firstOrNull??'صنف',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13.5,color:A2Z.inkOf(context)))),
              Text('${m['details']?['delta']}',style:TextStyle(fontFamily:'A2Z',fontWeight:FontWeight.w900,fontSize:16,color:_deltaColor(context,m['details']?['delta']))),
            ]),
            const SizedBox(height:4),
            ServerInfoRow(label:'التوقيت',value:'${m['createdAt']}',icon:Icons.schedule_rounded),
            ServerInfoRow(label:'الرصيد قبل',value:'${m['details']?['before']}'),
            ServerInfoRow(label:'الرصيد بعد',value:'${m['details']?['after']}'),
          ])),
        ],
      ])))));
  }
}
