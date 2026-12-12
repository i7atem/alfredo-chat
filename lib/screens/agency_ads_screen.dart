import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AgencyAdsScreen extends StatefulWidget {
  const AgencyAdsScreen({super.key, required this.english});
  final bool english;
  @override State<AgencyAdsScreen> createState() => _AgencyAdsScreenState();
}
class _AgencyAdsScreenState extends State<AgencyAdsScreen> {
  final db=Supabase.instance.client; final input=TextEditingController();
  bool loading=true,busy=false,canPublish=false; int adPrice=100; List<Map<String,dynamic>> ads=[];
  String tr(String a,String b)=>widget.english?b:a;
  @override void initState(){super.initState();load();}
  @override void dispose(){input.dispose();super.dispose();}
  Future<void> load() async {
    setState(()=>loading=true);
    try{
      final uid=db.auth.currentUser!.id;
      final own=await db.from('agencies').select('id').eq('owner_id',uid).maybeSingle();
      canPublish=own!=null;
      final price=await db.rpc('get_agency_ad_price');
      adPrice=(price as num?)?.toInt()??100;
      final rows=await db.from('agency_ads').select('id,agency_id,advertiser_id,body,is_pinned,created_at,expires_at,agencies(name,avatar_url)')
        .eq('status','published').gt('expires_at',DateTime.now().toUtc().toIso8601String())
        .order('is_pinned',ascending:false).order('created_at',ascending:false);
      final result=List<Map<String,dynamic>>.from(rows);
      final ids=result.map((e)=>e['advertiser_id'].toString()).toSet().toList();
      if(ids.isNotEmpty){
        final people=await db.from('member_directory').select('user_id,user_code,display_name,avatar_url,bio').inFilter('user_id',ids);
        final byId={for(final p in people)p['user_id'].toString():p};
        for(final ad in result){ad['advertiser']=byId[ad['advertiser_id'].toString()];}
      }
      if(mounted)setState(()=>ads=result.where((a)=>a['advertiser']!=null).toList());
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> publish() async {
    if(input.text.trim().isEmpty||busy)return;setState(()=>busy=true);
    try{await db.rpc('create_agency_ad',params:{'p_body':input.text.trim()});input.clear();await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> report(Map<String,dynamic> ad) async {
    final c=TextEditingController();
    final reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      backgroundColor:const Color(0xFF1B1030),title:Text(tr('الإبلاغ عن الإعلان','Report ad'),style:const TextStyle(color:Colors.white)),
      content:TextField(controller:c,maxLength:300,style:const TextStyle(color:Colors.white),decoration:InputDecoration(hintText:tr('سبب الإبلاغ','Reason for report'))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:Text(tr('إرسال','Submit')))]));
    c.dispose();if(reason==null||reason.length<2)return;
    try{await db.rpc('report_agency_ad',params:{'p_ad_id':ad['id'],'p_reason':reason});if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم إرسال البلاغ.','Report sent.'))));}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  Future<void> edit(Map<String,dynamic> ad) async {
    final c=TextEditingController(text:ad['body'].toString());bool pin=ad['is_pinned']==true;
    final result=await showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(
      backgroundColor:const Color(0xFF1B1030),title:Text(tr('تعديل الإعلان','Edit ad'),style:const TextStyle(color:Colors.white)),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:c,maxLength:500,maxLines:4,style:const TextStyle(color:Colors.white)),
        CheckboxListTile(value:pin,onChanged:(v)=>setD(()=>pin=v??false),title:Text(tr('تثبيت الإعلان','Pin ad'),style:const TextStyle(color:Colors.white)),activeColor:const Color(0xFFFFD778))]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,{'body':c.text.trim(),'pin':pin}),child:Text(tr('حفظ','Save')))])));
    c.dispose();if(result==null)return;
    try{await db.rpc('update_agency_ad',params:{'p_ad_id':ad['id'],'p_body':result['body'],'p_is_pinned':result['pin']});await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  Future<void> remove(Map<String,dynamic> ad) async {
    try{await db.rpc('delete_agency_ad',params:{'p_ad_id':ad['id']});await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  void openAdvertiser(Map<String,dynamic> p)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>_AgencyAdvertiserProfile(english:widget.english,person:p)));
  @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
    backgroundColor:const Color(0xFF090316),appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,title:Text(tr('إعلانات الوكالات','Agency ads'))),
    body:loading?const Center(child:CircularProgressIndicator(color:Color(0xFFFFD778))):ListView(padding:const EdgeInsets.all(14),children:[
      if(canPublish)Container(padding:const EdgeInsets.all(14),margin:const EdgeInsets.only(bottom:14),decoration:BoxDecoration(color:const Color(0xE61B1030),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x667C3AED))),child:Column(children:[
        TextField(controller:input,maxLength:500,maxLines:3,style:const TextStyle(color:Colors.white),decoration:InputDecoration(hintText:tr('اكتب إعلاناً نصياً فقط...','Write a text-only ad...'),hintStyle:const TextStyle(color:Colors.white54))),
        Align(alignment:AlignmentDirectional.centerStart,child:Text(tr('مدة الإعلان 24 ساعة. سعر النشر: ','Ad duration: 24 hours. Publish price: ')+adPrice.toString()+' '+tr('عملة، تُخصم عند النشر فقط.','coins, charged only when publishing.'),style:const TextStyle(color:Colors.white60,fontSize:11))),
        const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:publish,child:Text(tr('نشر الإعلان','Publish ad'))))])),
      ...ads.map((ad){
        final agency=(ad['agencies'] as Map?)?.cast<String,dynamic>()??<String,dynamic>{};
        final person=ad['advertiser'] as Map<String,dynamic>;final mine=ad['advertiser_id']==db.auth.currentUser!.id;
        final date=DateTime.tryParse(ad['created_at'].toString())?.toLocal();
        return InkWell(onTap:()=>openAdvertiser(person),borderRadius:BorderRadius.circular(18),child:Container(margin:const EdgeInsets.only(bottom:12),padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xE61B1030),borderRadius:BorderRadius.circular(18),border:Border.all(color:ad['is_pinned']==true?const Color(0xFFFFD778):const Color(0x667C3AED))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[const Icon(Icons.business_rounded,color:Color(0xFFFFD778)),const SizedBox(width:8),Expanded(child:Text((agency['name']??tr('وكالة','Agency')).toString(),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold))),if(ad['is_pinned']==true)const Icon(Icons.push_pin,color:Color(0xFFFFD778),size:17)]),
          const SizedBox(height:8),Text(ad['body'].toString(),style:const TextStyle(color:Colors.white,fontSize:15,height:1.5)),const Divider(color:Colors.white24,height:18),
          Row(children:[CircleAvatar(radius:14,backgroundImage:(person['avatar_url']??'').toString().isEmpty?null:NetworkImage(person['avatar_url'].toString()),child:(person['avatar_url']??'').toString().isEmpty?const Icon(Icons.person,size:16):null),const SizedBox(width:8),Expanded(child:Text('${person['display_name']} • ID ${person['user_code']}',style:const TextStyle(color:Colors.white70,fontSize:12))),if(date!=null)Text('${date.day}/${date.month}/${date.year}',style:const TextStyle(color:Colors.white38,fontSize:10))]),
          if(mine)Row(mainAxisAlignment:MainAxisAlignment.end,children:[IconButton(onPressed:()=>edit(ad),icon:const Icon(Icons.edit,color:Color(0xFFFFD778))),IconButton(onPressed:()=>remove(ad),icon:const Icon(Icons.delete_outline,color:Colors.redAccent))])
          else Align(alignment:AlignmentDirectional.centerEnd,child:TextButton.icon(onPressed:()=>report(ad),icon:const Icon(Icons.flag_outlined,size:16),label:Text(tr('إبلاغ','Report'))))
        ])));
      }),
      if(ads.isEmpty)Center(child:Padding(padding:const EdgeInsets.all(30),child:Text(tr('لا توجد إعلانات نشطة حالياً.','No active ads right now.'),style:const TextStyle(color:Colors.white60))))
    ])));
}
class _AgencyAdvertiserProfile extends StatelessWidget{
 const _AgencyAdvertiserProfile({required this.english,required this.person});
 final bool english;final Map<String,dynamic> person;
 @override Widget build(BuildContext context)=>Directionality(textDirection:english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
  backgroundColor:const Color(0xFF090316),appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,title:Text(english?'Advertiser profile':'حساب المعلن')),
  body:Center(child:Container(margin:const EdgeInsets.all(20),padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:const Color(0xE61B1030),borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0x667C3AED))),child:Column(mainAxisSize:MainAxisSize.min,children:[
    CircleAvatar(radius:42,backgroundImage:(person['avatar_url']??'').toString().isEmpty?null:NetworkImage(person['avatar_url'].toString()),child:(person['avatar_url']??'').toString().isEmpty?const Icon(Icons.person,size:36):null),
    const SizedBox(height:12),Text((person['display_name']??'').toString(),style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
    Text('ID ${person['user_code']}',style:const TextStyle(color:Color(0xFFFFD778))),const SizedBox(height:10),
    Text((person['bio']??'').toString(),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70))
  ])))));
}
