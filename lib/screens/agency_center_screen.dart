import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'agency_ads_screen.dart';
import 'agency_public_profile_screen.dart';
import '../widgets/agency_financial_reports.dart';

class AgencyCenterScreen extends StatefulWidget {
  const AgencyCenterScreen({super.key, required this.english});
  final bool english;
  @override State<AgencyCenterScreen> createState() => _AgencyCenterScreenState();
}

class _AgencyCenterScreenState extends State<AgencyCenterScreen> {
  final db = Supabase.instance.client;
  final name = TextEditingController();
  final phone = TextEditingController();
  final agencyNameEdit = TextEditingController();
  final agencyBio = TextEditingController();
  String? agencyAvatarUrl, agencyBackgroundUrl;
  bool loading = true, busy = false;
  Duration? cooldownRemaining;
  Timer? cooldownTimer;
  bool isAgencyOwner = false, isAgencyAssistant = false;
  Map<String,dynamic>? application, agency, membership;
  List<Map<String,dynamic>> agencies = [], assistantAgencies = [], requests = [], members = [], exitRequests = [], teamAssistants = [], teamModerators = []; Map<String,dynamic>? myExitRequest; String? selectedAgencyId;
  String? documentPath;
  String tr(String a,String b)=>widget.english?b:a;

  @override void initState(){super.initState();load();}
  @override void dispose(){cooldownTimer?.cancel();name.dispose();phone.dispose();agencyNameEdit.dispose();agencyBio.dispose();super.dispose();}

  Future<void> load() async {
    if(mounted)setState(()=>loading=true);
    try {
      final uid=db.auth.currentUser!.id;
      final a=await db.from('agency_applications').select().eq('applicant_id',uid).order('created_at',ascending:false).limit(1).maybeSingle();
      final ownedAgency=await db.from('agencies').select('id,owner_id,name,status,created_at,agency_number,avatar_url,background_url,bio').eq('owner_id',uid).maybeSingle();
      final assistantRoles=List<Map<String,dynamic>>.from(await db.from('agency_team_roles').select('agency_id').eq('user_id',uid).eq('role','assistant').eq('is_active',true));
      final assistantIds=assistantRoles.map((r)=>r['agency_id'].toString()).toSet().toList();
      final assistantRows=assistantIds.isEmpty
          ? <Map<String,dynamic>>[]
          : List<Map<String,dynamic>>.from(await db.from('agencies').select('id,owner_id,name,status,created_at,agency_number,avatar_url,background_url,bio').inFilter('id',assistantIds).eq('status','active').order('name'));
      final managedRows=<Map<String,dynamic>>[
        if(ownedAgency!=null) Map<String,dynamic>.from(ownedAgency),
        ...assistantRows.where((r)=>r['owner_id']!=uid),
      ];
      Map<String,dynamic>? own;
      for(final row in managedRows){if(row['id'].toString()==selectedAgencyId){own=row;break;}}
      own ??= ownedAgency ?? (assistantRows.isNotEmpty?assistantRows.first:null);
      final ownerView=own!=null && own['owner_id']==uid;
      final assistantView=own!=null && !ownerView && assistantIds.contains(own['id'].toString());
      final m=await db.from('agency_memberships').select().eq('host_id',uid).order('requested_at',ascending:false).limit(1).maybeSingle();
      final myExit=await db.from('agency_exit_requests').select('id,status,requested_at').eq('host_id',uid).eq('status','pending').order('requested_at',ascending:false).limit(1).maybeSingle();
      final lastApprovedExit=await db.from('agency_exit_requests').select('decided_at').eq('host_id',uid).eq('status','approved').order('decided_at',ascending:false).limit(1).maybeSingle();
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
      final list=List<Map<String,dynamic>>.from(await db.from('agencies').select('id,name,owner_id,agency_number,avatar_url,bio').eq('status','active').order('name'));
      List<Map<String,dynamic>> pending=[], active=[], exits=[], teamAssistantRows=[], teamModeratorRows=[];
      if(own!=null){
        pending=List<Map<String,dynamic>>.from(await db.from('agency_memberships').select('id,host_id,status,requested_at').eq('agency_id',own['id']).eq('status','pending').order('requested_at'));
        active=List<Map<String,dynamic>>.from(await db.from('agency_memberships').select('id,host_id,status,requested_at').eq('agency_id',own['id']).eq('status','active').order('requested_at'));
        exits=List<Map<String,dynamic>>.from(await db.from('agency_exit_requests').select('id,host_id,status,requested_at').eq('agency_id',own['id']).eq('status','pending').order('requested_at'));
        final ids={...pending.map((x)=>x['host_id'].toString()),...active.map((x)=>x['host_id'].toString()),...exits.map((x)=>x['host_id'].toString())}.toList();
        if(ids.isNotEmpty){
          final people=await db.from('member_directory').select('user_id,user_code,display_name,avatar_url,cover_url,bio,created_at,support_level,is_private').inFilter('user_id',ids);
          final byId={for(final p in people)p['user_id'].toString():p};
          pending=[for(final x in pending){...x,'person':byId[x['host_id'].toString()]}];
          active=[for(final x in active){...x,'person':byId[x['host_id'].toString()]}];
          exits=[for(final x in exits){...x,'person':byId[x['host_id'].toString()]}];
        }
        if(ownerView){
          final teamRows=List<Map<String,dynamic>>.from(await db.from('agency_team_roles').select('user_id,role').eq('agency_id',own['id']).eq('is_active',true));
          final teamIds=teamRows.map((x)=>x['user_id'].toString()).toSet().toList();
          Map<String,dynamic> byTeamId={};
          if(teamIds.isNotEmpty){
            final people=await db.from('member_directory').select('user_id,user_code,display_name,avatar_url,cover_url,bio,created_at,support_level,is_private').inFilter('user_id',teamIds);
            byTeamId={for(final p in people)p['user_id'].toString():p};
          }
          teamAssistantRows=[for(final x in teamRows.where((x)=>x['role']=='assistant')){...x,'person':byTeamId[x['user_id'].toString()]}];
          teamModeratorRows=[for(final x in teamRows.where((x)=>x['role']=='moderator')){...x,'person':byTeamId[x['user_id'].toString()]}];
        }
      }
      if(mounted)setState((){
        application=a==null?null:Map<String,dynamic>.from(a);
        agency=own==null?null:Map<String,dynamic>.from(own);
        isAgencyOwner=ownerView;isAgencyAssistant=assistantView;
        assistantAgencies=managedRows;
        selectedAgencyId=own?['id']?.toString();
        if(own!=null){agencyNameEdit.text=(own['name']??'').toString();agencyBio.text=(own['bio']??'').toString();agencyAvatarUrl=own['avatar_url']?.toString();agencyBackgroundUrl=own['background_url']?.toString();}
        membership=m==null?null:Map<String,dynamic>.from(m);
        cooldownRemaining=currentCooldown;
        agencies=list;requests=pending;members=active;exitRequests=exits;teamAssistants=teamAssistantRows;teamModerators=teamModeratorRows;myExitRequest=myExit==null?null:Map<String,dynamic>.from(myExit);loading=false;
      });
    } catch(e){if(mounted){setState(()=>loading=false);_notice(e.toString());}}
  }

  void _notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  String _cooldownLabel(Duration value){
    final minutes=value.inMinutes+(value.inSeconds%60==0?0:1);
    final hours=minutes~/60,remainingMinutes=minutes%60;
    return hours>0?tr(' $hours ساعة و$remainingMinutes دقيقة',' $hours hr $remainingMinutes min'):tr(' $remainingMinutes دقيقة',' $remainingMinutes min');
  }
  Future<void> showAgencyMemberProfile(Map<String,dynamic>? person)async{
    if(person==null)return;
    final privateProfile=person['is_private']==true;
    await showModalBottomSheet<void>(
      context:context,backgroundColor:const Color(0xFF130629),
      shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(22))),
      builder:(ctx)=>SafeArea(child:Padding(
        padding:const EdgeInsets.all(18),
        child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          if(!privateProfile&&(person['cover_url']??'').toString().isNotEmpty)
            ClipRRect(borderRadius:BorderRadius.circular(14),child:Image.network(person['cover_url'].toString(),height:100,width:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const SizedBox.shrink())),
          const SizedBox(height:12),
          Row(children:[
            CircleAvatar(radius:28,backgroundImage:privateProfile||(person['avatar_url']??'').toString().isEmpty?null:NetworkImage(person['avatar_url'].toString()),child:privateProfile||(person['avatar_url']??'').toString().isEmpty?const Icon(Icons.person):null),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text((person['display_name']??'').toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:17)),
              Text('ID '+(person['user_code']??'').toString(),style:const TextStyle(color:Color(0xFFFFD778))),
            ])),
          ]),
          if(privateProfile)Padding(padding:const EdgeInsets.only(top:12),child:Text(tr('هذا الحساب يقيّد عرض تفاصيل الملف الشخصي.','This account limits profile details.'),style:const TextStyle(color:Colors.white54))),
          if(!privateProfile&&(person['bio']??'').toString().trim().isNotEmpty)
            Padding(padding:const EdgeInsets.only(top:12),child:Text(person['bio'].toString(),style:const TextStyle(color:Colors.white70,height:1.5))),
          if(!privateProfile)...[
            const SizedBox(height:10),
            Text(tr('مستوى الدعم: ','Support level: ')+(person['support_level']??1).toString(),style:const TextStyle(color:Colors.white60,fontSize:12)),
            if(DateTime.tryParse((person['created_at']??'').toString()) case final joinedAt?)
              Text(tr('تاريخ التسجيل: ','Joined: ')+joinedAt.toLocal().toString().split('.').first,style:const TextStyle(color:Colors.white54,fontSize:11)),
          ],
        ]),
      )),
    );
  }

  Future<void> openPublicAgency(Map<String,dynamic> row)async{
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>AgencyPublicProfileScreen(
      agencyId:row['id'].toString(),english:widget.english,
    )));
    if(mounted)await load();
  }


  Future<void> chooseAgencyAsset({required bool background}) async {
    final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:84);
    if(picked==null)return;
    setState(()=>busy=true);
    try{
      final uid=db.auth.currentUser!.id;
      final ext=picked.name.contains('.')?picked.name.split('.').last.toLowerCase():'jpg';
      final path='$uid/${background?'background':'avatar'}-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await db.storage.from('agency-assets').upload(path,File(picked.path),fileOptions:const FileOptions(upsert:false));
      final url=db.storage.from('agency-assets').getPublicUrl(path);
      if(mounted)setState(()=>background?agencyBackgroundUrl=url:agencyAvatarUrl=url);
    }catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> saveAgencyProfile() async {
    setState(()=>busy=true);
    try{
      await db.rpc('update_agency_profile',params:{
        'p_name':agencyNameEdit.text.trim(),'p_bio':agencyBio.text.trim(),
        'p_avatar_url':agencyAvatarUrl??'','p_background_url':agencyBackgroundUrl??''
      });
      _notice(tr('تم حفظ معلومات الوكالة.','Agency information saved.'));
      await load();
    }catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> chooseDocument() async {
    final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:82);
    if(picked==null)return;
    setState(()=>busy=true);
    try{
      final uid=db.auth.currentUser!.id;
      final ext=picked.name.contains('.')?picked.name.split('.').last.toLowerCase():'jpg';
      final path='$uid/identity-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await db.storage.from('agency-verification-docs').upload(path,File(picked.path),fileOptions:const FileOptions(upsert:false));
      if(mounted)setState(()=>documentPath=path);
      _notice(tr('تم اختيار وثيقة الهوية بأمان.','Identity document uploaded securely.'));
    }catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> submitApplication() async {
    if(name.text.trim().length<2||phone.text.trim().length<7||documentPath==null){_notice(tr('أكمل اسم الوكالة ورقم الجوال وارفع صورة الهوية.','Enter agency name and phone, then upload an ID image.'));return;}
    setState(()=>busy=true);
    try{
      await db.rpc('submit_agency_application',params:{'p_agency_name':name.text.trim(),'p_phone_e164':phone.text.trim(),'p_id_document_path':documentPath});
      _notice(tr('تم إرسال طلب فتح الوكالة للإدارة.','Agency application sent for admin review.'));
      await load();
    }catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> requestJoin(String agencyId) async {
    setState(()=>busy=true);
    try{await db.rpc('request_agency_membership',params:{'p_agency_id':agencyId});_notice(tr('تم إرسال طلب الانضمام للوكيل.','Membership request sent to the agent.'));await load();}
    catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> decide(Map<String,dynamic> row,bool accept) async {
    setState(()=>busy=true);
    try{await db.rpc('decide_agency_membership',params:{'p_membership_id':row['id'],'p_approve':accept});_notice(accept?tr('تم قبول المضيف وإضافته لمحادثة الوكالة.','Host accepted and added to agency chat.'):tr('تم رفض الطلب.','Request declined.'));await load();}
    catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> requestExit() async {
    setState(()=>busy=true);
    try{await db.rpc('request_agency_exit');_notice(tr('تم إرسال طلب الخروج للوكيل والمساعدين.','Exit request sent to the agent and assistants.'));await load();}
    catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> cancelExit() async {
    if(myExitRequest==null)return;
    setState(()=>busy=true);
    try{await db.rpc('cancel_agency_exit_request',params:{'p_request_id':myExitRequest!['id']});_notice(tr('تم إلغاء طلب الخروج.','Exit request cancelled.'));await load();}
    catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> decideExit(Map<String,dynamic> row,bool accept) async {
    String reason='';
    if(!accept){
      final c=TextEditingController();
      reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:const Color(0xFF1B1030),title:Text(tr('سبب رفض طلب الخروج (اختياري)','Exit rejection reason (optional)'),style:const TextStyle(color:Colors.white)),content:TextField(controller:c,maxLength:300,style:const TextStyle(color:Colors.white)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,''),child:Text(tr('تخطي','Skip'))),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:Text(tr('تأكيد','Confirm')))]))??'';
      c.dispose();
    }
    setState(()=>busy=true);
    try{await db.rpc('decide_agency_exit',params:{'p_request_id':row['id'],'p_approve':accept,'p_reason':reason});_notice(accept?tr('تمت الموافقة على الخروج.','Exit approved.'):tr('تم رفض طلب الخروج.','Exit request declined.'));await load();}
    catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> cancelJoin() async {
    if(membership==null)return;
    setState(()=>busy=true);
    try{await db.rpc('cancel_agency_membership_request',params:{'p_membership_id':membership!['id']});_notice(tr('تم إلغاء طلب الانضمام.','Join request cancelled.'));await load();}
    catch(e){_notice(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> openChat() async {
    try {
      final chat=await db.from('conversations').select('id').eq('agency_id',agency!['id']).single();
      if(!mounted)return;
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>AgencyChatScreen(english:widget.english,conversationId:chat['id'].toString(),agencyName:agency!['name'].toString())));
    } catch(e) {
      _notice(tr('تعذر فتح محادثة الوكالة حالياً. حاول مرة ثانية.','Could not open the agency chat. Please try again.'));
      debugPrint('Agency chat open failed: $e');
    }
  }

  Widget panel(Widget child)=>Container(margin:const EdgeInsets.only(bottom:12),padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xE61B1030),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x667C3AED))),child:child);
  Widget heading(String s)=>Padding(padding:const EdgeInsets.only(bottom:10,top:6),child:Text(s,style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.w900,fontSize:16)));

  @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
    backgroundColor:const Color(0xFF090316),
    appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,title:Text(tr('الوكالات','Agencies')),actions:[IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>AgencyAdsScreen(english:widget.english))),icon:const Icon(Icons.notifications_active_rounded,color:Color(0xFFFFD778)),tooltip:tr('إعلانات الوكالات','Agency ads')),IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
    body:loading?const Center(child:CircularProgressIndicator(color:Color(0xFFFFD778))):ListView(padding:const EdgeInsets.all(14),children:[
      if(assistantAgencies.length>1)panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(tr('اختر الوكالة','Select agency'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
        DropdownButtonFormField<String>(
          value:selectedAgencyId,
          dropdownColor:const Color(0xFF1B1030),
          decoration:const InputDecoration(enabledBorder:UnderlineInputBorder(borderSide:BorderSide(color:Colors.white24))),
          items:assistantAgencies.map((a)=>DropdownMenuItem<String>(value:a['id'].toString(),child:Text(a['name'].toString(),style:const TextStyle(color:Colors.white)))).toList(),
          onChanged:busy?null:(value){if(value!=null){setState(()=>selectedAgencyId=value);load();}},
        ),
      ])),
      if(agency!=null)...[
        panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(agency!['name'].toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:19)),
          Text(tr('رقم الوكالة: ','Agency number: ')+(agency!['agency_number']??'').toString(),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold,fontSize:11)),
          Text(isAgencyOwner?tr('أنت مدير هذه الوكالة','You manage this agency'):tr('أنت مساعد في هذه الوكالة','You are an assistant in this agency'),style:const TextStyle(color:Colors.white70)),
          const SizedBox(height:10),
          FilledButton.icon(onPressed:openChat,icon:const Icon(Icons.forum),label:Text(tr('محادثة الوكالة','Agency group chat'))),
          OutlinedButton.icon(onPressed:()=>openPublicAgency(agency!),icon:const Icon(Icons.public),label:Text(tr('صفحة الوكالة العامة','Public agency page'))),
          if(isAgencyOwner||isAgencyAssistant)Text(tr('طلبات الانضمام','Membership requests'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
          if((isAgencyOwner||isAgencyAssistant)&&requests.isEmpty)Text(tr('لا توجد طلبات معلقة.','No pending requests.'),style:const TextStyle(color:Colors.white60)),
          if(isAgencyOwner||isAgencyAssistant)...requests.map((r)=>ListTile(contentPadding:EdgeInsets.zero,title:Text((r['person']?['display_name']??'Host').toString(),style:const TextStyle(color:Colors.white)),subtitle:Text(
                'ID ${r['person']?['user_code']??''} • ${tr('مستوى الدعم','Support level')} ${r['person']?['support_level']??1}',
                style:const TextStyle(color:Colors.white60,fontSize:11),
              ),trailing:Wrap(children:[IconButton(onPressed:busy?null:()=>decide(r,false),icon:const Icon(Icons.close,color:Colors.redAccent)),IconButton(onPressed:busy?null:()=>decide(r,true),icon:const Icon(Icons.check_circle,color:Colors.greenAccent))]))),
          if(isAgencyOwner||isAgencyAssistant)const Divider(color:Colors.white24),
          if(isAgencyOwner||isAgencyAssistant)Text(tr('طلبات الخروج','Exit requests'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
          if((isAgencyOwner||isAgencyAssistant)&&exitRequests.isEmpty)Text(tr('لا توجد طلبات خروج معلقة.','No pending exit requests.'),style:const TextStyle(color:Colors.white60)),
          if(isAgencyOwner||isAgencyAssistant)...exitRequests.map((r)=>ListTile(contentPadding:EdgeInsets.zero,title:Text((r['person']?['display_name']??'Host').toString(),style:const TextStyle(color:Colors.white)),subtitle:Text('ID ${r['person']?['user_code']??''}',style:const TextStyle(color:Colors.white60)),trailing:Wrap(children:[IconButton(onPressed:busy?null:()=>decideExit(r,false),icon:const Icon(Icons.close,color:Colors.redAccent)),IconButton(onPressed:busy?null:()=>decideExit(r,true),icon:const Icon(Icons.check_circle,color:Colors.greenAccent))]))),
          if(isAgencyOwner||isAgencyAssistant)const Divider(color:Colors.white24),
          if(isAgencyOwner||isAgencyAssistant)Text(tr('المضيفون المنضمون','Joined hosts'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
          if(isAgencyOwner||isAgencyAssistant)...members.map((r)=>ListTile(
             onTap:()=>showAgencyMemberProfile(r['person']==null?null:Map<String,dynamic>.from(r['person'] as Map)),
             contentPadding:EdgeInsets.zero,
             leading:CircleAvatar(backgroundImage:r['person']?['is_private']==true||(r['person']?['avatar_url']??'').toString().isEmpty?null:NetworkImage(r['person']['avatar_url'].toString()),child:r['person']?['is_private']==true||(r['person']?['avatar_url']??'').toString().isEmpty?const Icon(Icons.person):null),
             title:Text((r['person']?['display_name']??'Host').toString(),style:const TextStyle(color:Colors.white)),
             subtitle:Text('ID ${r['person']?['user_code']??''}',style:const TextStyle(color:Colors.white60)),
           )),
          if(isAgencyOwner)...[
            const Divider(color:Colors.white24),
            Text(tr('المساعدون','Assistants'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
            if(teamAssistants.isEmpty)Text(tr('لا يوجد مساعدون حالياً.','No assistants yet.'),style:const TextStyle(color:Colors.white60)),
            ...teamAssistants.map((r)=>ListTile(onTap:()=>showAgencyMemberProfile(r['person']==null?null:Map<String,dynamic>.from(r['person'] as Map)),contentPadding:EdgeInsets.zero,leading:const Icon(Icons.verified_user,color:Colors.redAccent),title:Text((r['person']?['display_name']??'').toString(),style:const TextStyle(color:Colors.white)),subtitle:Text('ID ${r['person']?['user_code']??''}',style:const TextStyle(color:Colors.white60)))),
            const SizedBox(height:6),
            Text(tr('المشرفون','Moderators'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
            if(teamModerators.isEmpty)Text(tr('لا يوجد مشرفون حالياً.','No moderators yet.'),style:const TextStyle(color:Colors.white60)),
            ...teamModerators.map((r)=>ListTile(onTap:()=>showAgencyMemberProfile(r['person']==null?null:Map<String,dynamic>.from(r['person'] as Map)),contentPadding:EdgeInsets.zero,leading:const Icon(Icons.verified,color:Colors.lightBlueAccent),title:Text((r['person']?['display_name']??'').toString(),style:const TextStyle(color:Colors.white)),subtitle:Text('ID ${r['person']?['user_code']??''}',style:const TextStyle(color:Colors.white60)))),
          ],
        ])),
      ],

      if(isAgencyOwner)panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr('معلومات الوكالة','Agency profile'),style:const TextStyle(color:Color(0xFFFFD778),fontWeight:FontWeight.bold)),
          if(agencyBackgroundUrl!=null)ClipRRect(borderRadius:BorderRadius.circular(12),child:Image.network(agencyBackgroundUrl!,height:110,width:double.infinity,fit:BoxFit.cover)),
          Row(children:[
            CircleAvatar(radius:28,backgroundImage:agencyAvatarUrl==null?null:NetworkImage(agencyAvatarUrl!),child:agencyAvatarUrl==null?const Icon(Icons.business,color:Color(0xFFFFD778)):null),
            const SizedBox(width:10),
            Expanded(child:Wrap(spacing:8,children:[
              OutlinedButton(onPressed:busy?null:()=>chooseAgencyAsset(background:false),child:Text(tr('صورة الوكالة','Agency photo'))),
              OutlinedButton(onPressed:busy?null:()=>chooseAgencyAsset(background:true),child:Text(tr('خلفية الوكالة','Agency background'))),
            ])),
          ]),
          TextField(controller:agencyNameEdit,style:const TextStyle(color:Colors.white),decoration:InputDecoration(labelText:tr('اسم الوكالة','Agency name'),labelStyle:const TextStyle(color:Colors.white60))),
          TextField(controller:agencyBio,maxLines:5,maxLength:1500,style:const TextStyle(color:Colors.white),decoration:InputDecoration(labelText:tr('السيرة الذاتية للوكالة','Agency biography'),hintText:tr('اكتب نبذة الوكالة وأهدافها وشروط الانضمام...','Describe the agency, its goals and joining terms...'),labelStyle:const TextStyle(color:Colors.white60))),
          SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:saveAgencyProfile,child:Text(tr('حفظ المعلومات','Save profile')))),
        ])),
      if(isAgencyOwner||membership!=null) AgencyFinancialReports(
        agentView:isAgencyOwner,
        agencyId:agency?['id']?.toString(),
        hostId:db.auth.currentUser!.id,
        english:widget.english,
      ),
      if(cooldownRemaining!=null)panel(Row(children:[
        const Icon(Icons.hourglass_top,color:Color(0xFFFFD778)),const SizedBox(width:8),
        Expanded(child:Text(tr('الوقت المتبقي قبل الانضمام إلى وكالة أخرى أو فتح وكالة: ','Time remaining before joining another agency or opening one: ')+_cooldownLabel(cooldownRemaining!),style:const TextStyle(color:Colors.white70))),
      ])),
      if(agency==null && application!=null && application!['status']=='pending') panel(ListTile(leading:const Icon(Icons.hourglass_top,color:Color(0xFFFFD778)),title:Text(tr('طلبك قيد المراجعة','Application under review'),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold)),subtitle:Text(application!['agency_name'].toString(),style:const TextStyle(color:Colors.white70)))),
      if(agency==null && application!=null && application!['status']=='rejected') panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(tr('تم رفض طلب الوكالة','Agency application declined'),style:const TextStyle(color:Colors.redAccent,fontWeight:FontWeight.bold)),Text((application!['review_note']??'').toString(),style:const TextStyle(color:Colors.white70))])),
      if(agency==null && membership?['status']!='active' && (application==null||application!['status']=='rejected'||application!['status']=='withdrawn'))...[
        heading(tr('فتح وكالة جديدة','Apply to open an agency')),
        panel(Column(children:[
          TextField(controller:name,style:const TextStyle(color:Colors.white),decoration:InputDecoration(labelText:tr('اسم الوكالة','Agency name'),labelStyle:const TextStyle(color:Colors.white60))),
          TextField(controller:phone,keyboardType:TextInputType.phone,style:const TextStyle(color:Colors.white),decoration:InputDecoration(labelText:tr('رقم الجوال','Mobile number'),labelStyle:const TextStyle(color:Colors.white60))),
          const SizedBox(height:10),
          OutlinedButton.icon(onPressed:busy?null:chooseDocument,icon:const Icon(Icons.badge_outlined),label:Text(documentPath==null?tr('رفع صورة الهوية','Upload identity document'):tr('تم رفع الهوية ✓','Identity uploaded ✓'))),
          const SizedBox(height:8),
          SizedBox(width:double.infinity,child:FilledButton(onPressed:busy||cooldownRemaining!=null?null:submitApplication,child:Text(tr('إرسال للإدارة للموافقة','Submit for admin approval')))),
        ])),
      ],
      if(agency==null && membership?['status']!='active')...[
        heading(tr('الوكالات المتاحة للانضمام','Agencies accepting hosts')),
        if(agencies.isEmpty)panel(Text(tr('لا توجد وكالات متاحة حالياً.','No agencies available.'),style:const TextStyle(color:Colors.white70))),
        ...agencies.map((a)=>panel(ListTile(
          onTap:()=>openPublicAgency(a),
          contentPadding:EdgeInsets.zero,
          leading:CircleAvatar(backgroundColor:const Color(0xFF281446),backgroundImage:(a['avatar_url']??'').toString().isEmpty?null:NetworkImage(a['avatar_url'].toString()),child:(a['avatar_url']??'').toString().isEmpty?const Icon(Icons.apartment,color:Color(0xFFFFD778)):null),
          title:Text(a['name'].toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold)),
          subtitle:Text(tr('رقم الوكالة: ','Agency number: ')+(a['agency_number']??'').toString(),style:const TextStyle(color:Colors.white60,fontSize:11)),
          trailing:FilledButton(onPressed:busy||membership?['status']=='pending'||cooldownRemaining!=null?null:()=>requestJoin(a['id'].toString()),child:Text(membership?['agency_id']==a['id']&&membership?['status']=='pending'?tr('قيد الانتظار','Pending'):tr('انضمام','Join'))),
        ))),
      ],
      if(membership!=null&&membership!['status']=='pending')panel(Text(tr('طلب الانضمام قيد موافقة الوكيل.','Your join request is awaiting agent approval.'),style:const TextStyle(color:Colors.white70))),
      if(membership!=null&&membership!['status']=='active')panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text(tr('أنت عضو في وكالة. ستجد محادثتها ضمن صفحة الوكالة.','You are an agency host. Its group chat is available in the agency area.'),style:const TextStyle(color:Colors.white70)),
   OutlinedButton.icon(onPressed:()=>openPublicAgency({'id':membership!['agency_id']}),icon:const Icon(Icons.public),label:Text(tr('عرض صفحة الوكالة','View agency page'))),
  const SizedBox(height:8),
  if(myExitRequest!=null)Row(children:[Expanded(child:Text(tr('طلب الخروج بانتظار موافقة الوكيل أو أحد المساعدين.','Your exit request is awaiting the agent or an assistant.'),style:const TextStyle(color:Color(0xFFFFD778)))),TextButton(onPressed:busy?null:cancelExit,child:Text(tr('إلغاء','Cancel')))])
  else SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:busy?null:requestExit,icon:const Icon(Icons.logout,color:Colors.redAccent),label:Text(tr('طلب مغادرة الوكالة','Request to leave agency'))))
])),
    ]),
  ));
}

class AgencyChatScreen extends StatefulWidget{
 const AgencyChatScreen({super.key,required this.english,required this.conversationId,required this.agencyName});
 final bool english;final String conversationId,agencyName;
 @override State<AgencyChatScreen> createState()=>_AgencyChatScreenState();
}
class _AgencyChatScreenState extends State<AgencyChatScreen>{
 final db=Supabase.instance.client;final input=TextEditingController();bool sending=false;
 String tr(String a,String b)=>widget.english?b:a;
 @override void dispose(){input.dispose();super.dispose();}
 Future<void> send()async{final body=input.text.trim();if(body.isEmpty||sending)return;setState(()=>sending=true);try{await db.from('messages').insert({'conversation_id':widget.conversationId,'sender_id':db.auth.currentUser!.id,'body':body});input.clear();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>sending=false);}}
 @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(backgroundColor:const Color(0xFF090316),appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,title:Text(widget.agencyName)),body:Column(children:[
 Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(stream:db.from('messages').stream(primaryKey:['id']).eq('conversation_id',widget.conversationId).order('created_at'),builder:(context,s){if(s.hasError)return Center(child:Text(s.error.toString(),style:const TextStyle(color:Colors.white70)));if(!s.hasData)return const Center(child:CircularProgressIndicator());final rows=s.data!;if(rows.isEmpty)return Center(child:Text(tr('ابدأوا التواصل داخل الوكالة.','Start the agency conversation.'),style:const TextStyle(color:Colors.white70)));return ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length,itemBuilder:(context,i){final m=rows[i];final mine=m['sender_id']==db.auth.currentUser!.id;return Align(alignment:mine?AlignmentDirectional.centerStart:AlignmentDirectional.centerEnd,child:Container(margin:const EdgeInsets.symmetric(vertical:4),padding:const EdgeInsets.all(11),constraints:const BoxConstraints(maxWidth:300),decoration:BoxDecoration(color:mine?const Color(0xFF49218A):const Color(0xFF211631),borderRadius:BorderRadius.circular(14)),child:Text(m['body'].toString(),style:const TextStyle(color:Colors.white))));});})),
 SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[Expanded(child:TextField(controller:input,style:const TextStyle(color:Colors.white),decoration:InputDecoration(hintText:tr('اكتب رسالة...','Write a message...'),hintStyle:const TextStyle(color:Colors.white54),filled:true,fillColor:const Color(0xFF211631),border:OutlineInputBorder(borderRadius:BorderRadius.circular(18),borderSide:BorderSide.none)))),IconButton(onPressed:sending?null:send,icon:const Icon(Icons.send_rounded,color:Color(0xFFFFD778)))]))),
 ])));
}
