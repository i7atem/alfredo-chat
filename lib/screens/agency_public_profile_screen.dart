import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AgencyPublicProfileScreen extends StatefulWidget {
  const AgencyPublicProfileScreen({super.key,required this.agencyId,required this.english});
  final String agencyId;
  final bool english;
  @override State<AgencyPublicProfileScreen> createState()=>_AgencyPublicProfileScreenState();
}

class _AgencyPublicProfileScreenState extends State<AgencyPublicProfileScreen>{
  final db=Supabase.instance.client;
  bool loading=true,busy=false;
  Duration? cooldownRemaining;
  Timer? cooldownTimer;
  Map<String,dynamic>? agency,owner,membership,teamRole,otherMembership;
  List<Map<String,dynamic>> members=[];
  String tr(String ar,String en)=>widget.english?en:ar;

  @override void initState(){super.initState();load();}
  @override void dispose(){cooldownTimer?.cancel();super.dispose();}

  Future<void> load()async{
    if(mounted)setState(()=>loading=true);
    try{
      final result=Map<String,dynamic>.from(await db.rpc('get_public_agency_profile',params:{'p_agency_id':widget.agencyId}) as Map);
      final memberRow=await db.from('agency_memberships').select('id,status,requested_at').eq('agency_id',widget.agencyId).eq('host_id',db.auth.currentUser!.id).order('requested_at',ascending:false).limit(1).maybeSingle();
      final otherMembershipRow=await db.from('agency_memberships').select('agency_id,status,agencies(name,agency_number)').eq('host_id',db.auth.currentUser!.id).neq('agency_id',widget.agencyId).inFilter('status',['active','pending']).order('requested_at',ascending:false).limit(1).maybeSingle();
      final lastApprovedExit=await db.from('agency_exit_requests').select('decided_at').eq('host_id',db.auth.currentUser!.id).eq('status','approved').order('decided_at',ascending:false).limit(1).maybeSingle();
      final decidedAt=DateTime.tryParse((lastApprovedExit?['decided_at']??'').toString());
      final cooldownUntil=decidedAt?.toUtc().add(const Duration(hours:1));
      final remaining=cooldownUntil?.difference(DateTime.now().toUtc());
      final currentCooldown=remaining!=null&&remaining>Duration.zero?remaining:null;
      cooldownTimer?.cancel();
      if(currentCooldown!=null){
        cooldownTimer=Timer.periodic(const Duration(seconds:1),(timer){
          if(!mounted){timer.cancel();return;}
          setState((){
            final next=(cooldownRemaining??currentCooldown!)-const Duration(seconds:1);
            cooldownRemaining=next>Duration.zero?next:null;
          });
          if(cooldownRemaining==null)timer.cancel();
        });
      }
      final roleRow=await db.from('agency_team_roles').select('role,is_active').eq('agency_id',widget.agencyId).eq('user_id',db.auth.currentUser!.id).eq('is_active',true).maybeSingle();
      if(!mounted)return;
      setState((){
        agency=Map<String,dynamic>.from(result['agency'] as Map);
        owner=result['owner'] is Map?Map<String,dynamic>.from(result['owner'] as Map):null;
        members=List<Map<String,dynamic>>.from((result['members'] as List? ?? const []).map((x)=>Map<String,dynamic>.from(x as Map)));
        membership=memberRow==null?null:Map<String,dynamic>.from(memberRow);
        otherMembership=otherMembershipRow==null?null:Map<String,dynamic>.from(otherMembershipRow);
        cooldownRemaining=currentCooldown;
        teamRole=roleRow==null?null:Map<String,dynamic>.from(roleRow);
        loading=false;
      });
    }catch(e){
      if(mounted){setState(()=>loading=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    }
  }

  String cooldownLabel(Duration value){
    final minutes=value.inMinutes+(value.inSeconds%60==0?0:1);
    final hours=minutes~/60,remainingMinutes=minutes%60;
    return hours>0?tr(' $hours ساعة و$remainingMinutes دقيقة',' $hours hr $remainingMinutes min'):tr(' $remainingMinutes دقيقة',' $remainingMinutes min');
  }

  Future<void> join()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      await db.rpc('request_agency_membership',params:{'p_agency_id':widget.agencyId});
      await load();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم إرسال طلب الانضمام.','Membership request sent.'))));
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));
    }finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> cancelJoin()async{
    if(busy||membership==null)return;
    setState(()=>busy=true);
    try{
      await db.rpc('cancel_agency_membership_request',params:{'p_membership_id':membership!['id']});
      await load();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم إلغاء الطلب.','Request cancelled.'))));
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));
    }finally{if(mounted)setState(()=>busy=false);}
  }

  Widget _image(String? url,{double? height,BoxFit fit=BoxFit.cover}){
    if(url==null||url.isEmpty)return Container(height:height,color:const Color(0xFF281446),alignment:Alignment.center,child:const Icon(Icons.apartment_rounded,color:Color(0xFFFFD778),size:38));
    return Image.network(url,height:height,width:double.infinity,fit:fit,errorBuilder:(_,__,___)=>Container(height:height,color:const Color(0xFF281446),alignment:Alignment.center,child:const Icon(Icons.apartment_rounded,color:Color(0xFFFFD778),size:38)));
  }

  Widget _panel(Widget child)=>Container(
    margin:const EdgeInsets.only(bottom:12),padding:const EdgeInsets.all(14),
    decoration:BoxDecoration(color:const Color(0xE61B1030),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x667C3AED))),
    child:child,
  );

  @override Widget build(BuildContext context){
    final isOwner=agency?['owner_id']==db.auth.currentUser?.id;
    final isTeam=teamRole?['is_active']==true;
    final pending=membership?['status']=='pending';
    final active=membership?['status']=='active';
    final blockedByOtherMembership=otherMembership!=null;
    return Directionality(
      textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
      child:Scaffold(
        backgroundColor:const Color(0xFF090316),
        appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,title:Text(tr('ملف الوكالة','Agency profile'))),
        body:loading?const Center(child:CircularProgressIndicator()):agency==null
          ?Center(child:Text(tr('تعذر تحميل الوكالة.','Could not load agency.'),style:const TextStyle(color:Colors.white70)))
          :ListView(padding:const EdgeInsets.all(14),children:[
            ClipRRect(borderRadius:BorderRadius.circular(22),child:Stack(children:[
              _image(agency!['background_url']?.toString(),height:155),
              Container(height:155,decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.transparent,Color(0xEE090316)]))),
              PositionedDirectional(start:16,bottom:14,child:Row(children:[
                CircleAvatar(radius:31,backgroundColor:const Color(0xFF281446),backgroundImage:(agency!['avatar_url']??'').toString().isEmpty?null:NetworkImage(agency!['avatar_url'].toString()),child:(agency!['avatar_url']??'').toString().isEmpty?const Icon(Icons.apartment,color:Color(0xFFFFD778),size:28):null),
                const SizedBox(width:12),
                Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text(agency!['name'].toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:19)),
                  Text(tr('رقم الوكالة: ','Agency number: ')+(agency!['agency_number']??'').toString(),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
                ]),
              ])),
            ])),
            const SizedBox(height:12),
            _panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(tr('نبذة الوكالة','About the agency'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold,fontSize:15)),
              const SizedBox(height:8),
              Text((agency!['bio']??tr('لا توجد نبذة مضافة.','No agency biography added.')).toString(),style:const TextStyle(color:Colors.white70,height:1.5)),
              const SizedBox(height:8),
              if(DateTime.tryParse((agency!['created_at']??'').toString()) case final createdAt?)
                Text(tr('تاريخ التأسيس: ','Established: ')+createdAt.toLocal().toString().split('.').first,style:const TextStyle(color:Colors.white54,fontSize:11)),
              if(owner!=null)...[
                const Divider(color:Colors.white24,height:20),
                Text(tr('الوكيل','Agent'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
                ListTile(contentPadding:EdgeInsets.zero,leading:CircleAvatar(backgroundImage:(owner!['avatar_url']??'').toString().isEmpty?null:NetworkImage(owner!['avatar_url'].toString()),child:(owner!['avatar_url']??'').toString().isEmpty?const Icon(Icons.person):null),title:Text((owner!['display_name']??'').toString(),style:const TextStyle(color:Colors.white)),subtitle:Text('ID '+(owner!['user_code']??'').toString(),style:const TextStyle(color:Colors.white60))),
              ],
            ])),
            _panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                Expanded(child:Text(tr('أعضاء الوكالة','Agency members'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold,fontSize:15))),
                Text(members.length.toString(),style:const TextStyle(color:Colors.white70,fontWeight:FontWeight.bold)),
              ]),
              if(members.isEmpty)Padding(padding:const EdgeInsets.only(top:10),child:Text(tr('لا يوجد مضيفون منضمون حالياً.','No joined hosts yet.'),style:const TextStyle(color:Colors.white60))),
              ...members.map((m)=>ListTile(
                contentPadding:EdgeInsets.zero,
                leading:CircleAvatar(backgroundImage:(m['avatar_url']??'').toString().isEmpty?null:NetworkImage(m['avatar_url'].toString()),child:(m['avatar_url']??'').toString().isEmpty?const Icon(Icons.person):null),
                title:Text((m['display_name']??'').toString(),style:const TextStyle(color:Colors.white)),
                subtitle:Text('ID '+(m['user_code']??'').toString(),style:const TextStyle(color:Colors.white60,fontSize:11)),
              )),
            ])),
            if(isOwner||isTeam)_panel(ListTile(leading:const Icon(Icons.verified_user,color:Color(0xFFFFD778)),title:Text(isOwner?tr('أنت وكيل هذه الوكالة','You are this agency agent'):tr('أنت ضمن فريق الوكالة','You are on this agency team'),style:const TextStyle(color:Colors.white)))),
            if(!isOwner&&!isTeam&&!active&&!pending&&!blockedByOtherMembership&&cooldownRemaining==null)
              SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:busy?null:join,icon:const Icon(Icons.person_add_alt_1),label:Text(tr('طلب الانضمام للوكالة','Request to join agency')))),
            if(cooldownRemaining!=null)_panel(Row(children:[
              const Icon(Icons.hourglass_top,color:Color(0xFFFFD778)),const SizedBox(width:8),
              Expanded(child:Text(tr('تقدر تطلب الانضمام بعد: ','You can request to join after: ')+cooldownLabel(cooldownRemaining!),style:const TextStyle(color:Colors.white70))),
            ])),
            if(blockedByOtherMembership)_panel(Row(children:[
              const Icon(Icons.info_outline,color:Color(0xFFFFD778)),const SizedBox(width:8),
              Expanded(child:Text(
                (otherMembership!['status']=='active'
                  ?tr('أنت منضم بالفعل إلى وكالة أخرى: ','You already belong to another agency: ')
                  :tr('لديك طلب انضمام معلّق لدى وكالة أخرى: ','You already have a pending request with another agency: '))+
                (((otherMembership!['agencies'] as Map?)?['name']??'').toString()),
                style:const TextStyle(color:Colors.white70),
              )),
            ])),
            if(pending)
              _panel(Row(children:[
                const Icon(Icons.hourglass_top,color:Color(0xFFFFD778)),
                const SizedBox(width:8),
                Expanded(child:Text(tr('طلبك بانتظار موافقة الوكيل أو المساعد.','Your request is awaiting the agent or an assistant.'),style:const TextStyle(color:Colors.white70))),
                TextButton(onPressed:busy?null:cancelJoin,child:Text(tr('إلغاء','Cancel'))),
              ])),
            if(active)_panel(Row(children:[const Icon(Icons.check_circle,color:Colors.greenAccent),const SizedBox(width:8),Expanded(child:Text(tr('أنت عضو في هذه الوكالة.','You are a member of this agency.'),style:const TextStyle(color:Colors.white70)))])),
          ]),
      ),
    );
  }
}