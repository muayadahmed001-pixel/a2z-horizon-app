import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../state/app_state.dart';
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
      title:Text('${p['name']}${v==null?'':' — ${v['label']}'}'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('الرصيد الحالي: $current خطوة'),
        const SizedBox(height:12),
        serverSelect(ctx,'نوع الحركة',reason,const {'RECEIPT':'استلام','DAMAGE':'تالف','COUNT':'جرد فعلي','CORRECTION':'تصحيح'},(r)=>change(()=>reason=r??'RECEIPT'),Icons.inventory_2_outlined),
        const SizedBox(height:12),
        TextField(controller:ctrl,keyboardType:const TextInputType.numberWithOptions(signed:true),onChanged:(_)=>change((){}),decoration:InputDecoration(labelText:reason=='COUNT'?'الكمية المعدودة':reason=='CORRECTION'?'فرق الكمية (+ أو -)':'عدد الخطوات')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),
        FilledButton(onPressed: int.tryParse(ctrl.text.trim())==null ? null:() {
          final n=int.parse(ctrl.text.trim());
          if((reason=='COUNT' && n<0)||(['RECEIPT','DAMAGE'].contains(reason)&&n<=0)||(reason=='CORRECTION'&&n==0)) return;
          Navigator.pop(ctx,{'id':p['id'],if(v!=null)'variantId':v['id'],'reason':reason,if(reason=='COUNT') ...{'expectedStock':current,'countedStock':n} else 'delta':reason=='DAMAGE'?-n:n});
        },child:const Text('اعتماد الحركة'))],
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
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(approve?'اعتماد التوريد المالي':'رفض التوريد المالي'),content:Text('${r['amount']} ${r['currency']} — ${r['branchName']}'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('رجوع')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد'))]));
    if(yes!=true || !valid) return;
    await run(() async{
      await api.post('/merchant/resolve-supply',data:{'requestId':r['id'],'approve':approve});
      await fetchSupply();
    });
  }
  @override
  Widget build(BuildContext context) {
    if(context.watch<AppState>().me?.id!=account || account==null) return const Scaffold(body:Center(child:Text('انتهت جلسة الحساب')));
    final locked=busy||key!=null;
    return Scaffold(appBar:AppBar(title:const Text('إدارة المخزون والتوريد'),actions:[IconButton(tooltip:'تحديث',onPressed:busy?null:()=>run(showSupply?fetchSupply:load),icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760),child:ListView(padding:const EdgeInsets.all(16),children:[
        if(busy) const LinearProgressIndicator(),
        if(error!=null) Semantics(liveRegion:true,child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
        if(receipt!=null) ListTile(leading:const Icon(Icons.check_circle_outline),title:SelectableText(receipt!)),
        if(key!=null) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
          const Text('حركة قيد التحقق. لا تنشئ حركة أخرى حتى استعادة النتيجة.'),
          OutlinedButton(onPressed:busy?null:()=>run(check),child:const Text('التحقق من الإيصال')),
          FilledButton(onPressed:busy?null:()=>run(send),child:const Text('إعادة المحاولة بالمفتاح نفسه'))
        ]))),
        serverSelect(context,'الإدارة',showSupply?'supply':'stock',const {'stock':'المخزون والجرد','supply':'طلبات التوريد المالي'},locked?null:(v)=>run(()async{setState(()=>showSupply=v=='supply');if(showSupply) await fetchSupply();}),Icons.dashboard_outlined),
        const SizedBox(height:12),
        if(showSupply)...[
          if(supply.isEmpty&&!busy) const Text('لا توجد طلبات توريد'),
          for(final r in supply) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('${r['branchName']} ← ${r['hqName']}',style:Theme.of(context).textTheme.titleMedium),
            Text('${r['amount']} ${r['currency']}'),
            Text(const {'PENDING_APPROVAL':'بانتظار الموافقة','EXECUTED':'منفذ','REJECTED':'مرفوض'}[r['status']]??'حالة غير معروفة'),
            if(r['canApprove']==true) Wrap(spacing:8,children:[FilledButton(onPressed:locked?null:()=>resolve(r,true),child:const Text('اعتماد')),OutlinedButton(onPressed:locked?null:()=>resolve(r,false),child:const Text('رفض'))])
          ])))
        ] else ...[
          serverSelect(context,'المتجر',store,{for(final s in stores)serverText(s,'id'):serverText(s,'name')},locked?null:(v){if(v!=null)run(()=>fetch(v));},Icons.storefront_outlined),
          const SizedBox(height:12),
          TextField(onChanged:(v)=>setState(()=>search=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'بحث عن صنف')),
          if(products.isEmpty&&!busy) const Padding(padding:EdgeInsets.all(12),child:Text('لا توجد أصناف متصلة')),
          for(final p in products.where((p)=>serverText(p,'name').toLowerCase().contains(search.toLowerCase())))
            Card(child:Column(children:[
              ListTile(title:Text(serverText(p,'name')),subtitle:Text('الكمية الإجمالية: ${p['stock']} خطوة'),trailing:serverRows(p['variants']).isEmpty&&['STOCK','PREPARED'].contains(p['stockType'])?IconButton(tooltip:'تعديل المخزون',onPressed:locked?null:()=>adjust(p,null),icon:const Icon(Icons.edit_outlined)):null),
              for(final v in serverRows(p['variants'])) ListTile(dense:true,title:Text(serverText(v,'label')),subtitle:Text('${v['stockSteps']} خطوة'),trailing:IconButton(tooltip:'جرد التشكيلة',onPressed:locked?null:()=>adjust(p,v),icon:const Icon(Icons.edit_outlined)))
            ])),
          const SizedBox(height:16),
          Text('أحدث حركات الجرد والتعديل',style:Theme.of(context).textTheme.titleLarge),
          if(movements.isEmpty) const Text('لا توجد حركات مسجلة'),
          for(final m in movements) ListTile(title:Text(products.where((p)=>p['id']==m['productId']).map((p)=>serverText(p,'name')).firstOrNull??'صنف'),subtitle:Text('${m['createdAt']} — ${m['details']?['before']} ← ${m['details']?['after']}'),trailing:Text('${m['details']?['delta']}'))
        ],
      ])))));
  }
}
