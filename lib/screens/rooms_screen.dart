import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/app_data_service.dart';
import '../services/voice_audio_service.dart';

const _bg = Color(0xFF0B1020), _panel = Color(0xFF151D33), _purple = Color(0xFF8872FF), _gold = Color(0xFFE7C77A), _muted = Color(0xFF98A4BE);


const Map<String,String> _roomBackgrounds = {
  'aurora': 'https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=900&q=85',
  'mountains': 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=900&q=85',
  'night_sky': 'https://images.unsplash.com/photo-1475274047050-1d0c0975c63e?w=900&q=85',
  'ocean': 'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?w=900&q=85',
  'forest': 'https://images.unsplash.com/photo-1448375240586-882707db888b?w=900&q=85',
  'desert': 'https://images.unsplash.com/photo-1509316785289-025f5b846b35?w=900&q=85',
  'city': 'https://images.unsplash.com/photo-1519608487953-e999c86e7455?w=900&q=85',
  'purple': 'https://images.unsplash.com/photo-1518837695005-2083093ee35b?w=900&q=85',
  'lake': 'https://images.unsplash.com/photo-1470770841072-f978cf4d019e?w=900&q=85',
  'galaxy': 'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?w=900&q=85',
};

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key, this.english = false});
  final bool english;
  @override State<RoomsScreen> createState() => _RoomsScreenState();
}
class _RoomsScreenState extends State<RoomsScreen> {
  final data = AppDataService.instance;
  List<Map<String,dynamic>> rooms = [];
  bool loading = true;
  String? error;
  String tr(String a,String b)=>widget.english?b:a;
  String get uid=>Supabase.instance.client.auth.currentUser!.id;
  Map<String,dynamic>? get mine { for(final r in rooms){if(r['owner_id']==uid)return r;} return null; }
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState(()=>loading=true);
    try { final result=await data.fetchRooms(); if(mounted)setState(()=>rooms=result); }
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  void notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> createRoom() async {
    if(mine!=null){notice(tr('لديك غرفة واحدة بالفعل.','You already have one room.'));return;}
    final n=TextEditingController(), d=TextEditingController(); int m=8;
    final ok=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(c)=>StatefulBuilder(builder:(c,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(c).viewInsets.bottom+24),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(tr('إنشاء غرفة صوتية','Create voice room'),style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
        const SizedBox(height:14),TextField(controller:n,maxLength:50,decoration:InputDecoration(labelText:tr('اسم الغرفة','Room name'))),
        TextField(controller:d,maxLength:300,decoration:InputDecoration(labelText:tr('الوصف','Description'))),
        Text(tr('عدد المايكات: ','Microphones: ')+m.toString()),
        Slider(value:m.toDouble(),min:1,max:30,divisions:29,activeColor:_gold,onChanged:(v)=>ss(()=>m=v.round())),
        FilledButton(onPressed:()=>n.text.trim().length>=2?Navigator.pop(c,true):null,child:Text(tr('إنشاء','Create')))
      ]))));
    if(ok==true){try{await data.createRoom(name:n.text,description:d.text,micCount:m);await load();}catch(e){notice(e.toString());}}
    n.dispose();d.dispose();
  }
  Future<void> deleteRoom(Map<String,dynamic> r) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(backgroundColor:_panel,title:Text(tr('حذف الغرفة؟','Delete room?')),content:Text(tr('سيتم حذف الغرفة نهائياً.','This room will be deleted.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(tr('حذف','Delete')))]));
    if(ok==true){try{await data.deleteRoom(r['id']);await load();}catch(e){notice(e.toString());}}
  }
  Future<void> enter(Map<String,dynamic> r) async {
    try{await data.joinRoom(r['id']);final fresh=await data.fetchRooms();final updated=fresh.firstWhere((x)=>x['id']==r['id']);if(!mounted)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>VoiceRoomScreen(room:updated,english:widget.english,isOwner:r['owner_id']==uid)));await load();}
    catch(e){notice(e.toString());}
  }
  @override Widget build(BuildContext context){
    final my=mine;
    return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:_bg,appBar:AppBar(backgroundColor:_bg,title:Text(tr('الرومات الصوتية','Voice rooms')),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      floatingActionButton:FloatingActionButton.extended(onPressed:loading?null:createRoom,backgroundColor:_purple,icon:const Icon(Icons.add),label:Text(tr('إنشاء غرفة','Create room'))),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error!,textAlign:TextAlign.center),TextButton(onPressed:load,child:Text(tr('إعادة المحاولة','Retry')))])):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(18),children:[
        Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF40347E),Color(0xFF192B49)])),child:Text(tr('مساحتك الصوتية 🎙️ اختر من 1 إلى 30 مقعداً للمايك.','Your voice space 🎙️ Choose 1 to 30 microphone seats.'),style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold))),
        if(my!=null)...[const SizedBox(height:20),Text(tr('غرفتي','My room'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),roomTile(my,true,()=>enter(my),()=>deleteRoom(my))],
        const SizedBox(height:20),Text(tr('الغرف المتاحة','Available rooms'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        ...rooms.where((r)=>r['owner_id']!=uid).map((r)=>roomTile(r,false,()=>enter(r),null)),
        if(rooms.where((r)=>r['owner_id']!=uid).isEmpty)Padding(padding:const EdgeInsets.all(24),child:Text(tr('لا توجد غرف مفتوحة حالياً.','No open rooms yet.'),textAlign:TextAlign.center,style:const TextStyle(color:_muted)))
      ]))
    ));
  }
  Widget roomTile(Map<String,dynamic> r,bool own,VoidCallback tap,VoidCallback? del){
    final owner=r['owner'] as Map<String,dynamic>?;
    return Card(color:_panel,child:ListTile(onTap:tap,leading:const Icon(Icons.graphic_eq,color:_gold),title:Text(r['name']??''),subtitle:Text((r['description']??'')+' • '+(owner?['display_name']??'Member')+' • '+(r['mic_count']??8).toString()+' mics'),trailing:own?PopupMenuButton(itemBuilder:(_)=>[PopupMenuItem(value:'delete',child:Text(tr('حذف الغرفة','Delete room')))],onSelected:(_)=>del?.call()):const Icon(Icons.chevron_right)));
  }
}

class VoiceRoomScreen extends StatefulWidget {
  const VoiceRoomScreen({super.key,required this.room,required this.english,required this.isOwner});
  final Map<String,dynamic> room; final bool english,isOwner;
  @override State<VoiceRoomScreen> createState()=>_VoiceRoomScreenState();
}
class _VoiceRoomScreenState extends State<VoiceRoomScreen>{
  final data=AppDataService.instance; bool busy=false, audioReady=false, micOn=false; String? audioError; RealtimeChannel? roomChannel;
  @override void initState(){super.initState();roomChannel=Supabase.instance.client.channel('room-members-'+widget.room['id'].toString()).onPostgresChanges(event:PostgresChangeEvent.all,schema:'public',table:'room_members',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'room_id',value:widget.room['id']),callback:(payload){refreshRoom();}).subscribe();connectAudio();}
  Future<void> connectAudio({bool enableMic=false}) async{if(mounted)setState(() {audioReady=false;micOn=false;});try{await VoiceAudioService.instance.connect(widget.room['id'],enableMicrophone:enableMic);if(mounted)setState(() {audioReady=true;audioError=null;micOn=enableMic;});}catch(e){if(mounted)setState(() {audioReady=false;audioError=e.toString();});}}
  Future<void> refreshRoom() async{try{final list=await data.fetchRooms();final found=list.firstWhere((r)=>r['id']==widget.room['id']);if(mounted)setState(()=>widget.room.addAll(found));}catch(_){}}
  String tr(String a,String b)=>widget.english?b:a;
  String get uid=>Supabase.instance.client.auth.currentUser!.id;
  bool get hasSeat=>(widget.room['members'] as List? ?? const []).any((m)=>m is Map && m['user_id']==uid && m['seat_number']!=null);
  int get micCount=>widget.room['mic_count'] as int;
  Future<void> manageSettings() async{
    final name=TextEditingController(text:widget.room['name']?.toString()??'');
    final description=TextEditingController(text:widget.room['description']?.toString()??'');
    int count=micCount; String backgroundKey=widget.room['background_key']?.toString()??'aurora'; bool isPublic=widget.room['is_public']!=false; String status=widget.room['status']?.toString()??'open';
    final saved=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(ctx).viewInsets.bottom+20),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(tr('إعدادات الغرفة','Room settings'),style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        TextField(controller:name,maxLength:50,decoration:InputDecoration(labelText:tr('اسم الغرفة','Room name'))),
        TextField(controller:description,maxLength:300,decoration:InputDecoration(labelText:tr('الوصف','Description'))),
        Text(tr('عدد المايكات: ','Microphone seats: ')+count.toString()),
        Slider(value:count.toDouble(),min:1,max:30,divisions:29,activeColor:_gold,onChanged:(v)=>ss(()=>count=v.round())),

        const SizedBox(height:8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ClipRRect(borderRadius:BorderRadius.circular(10),child:Image.network(_roomBackgrounds[backgroundKey]??_roomBackgrounds['aurora']!,width:64,height:48,fit:BoxFit.cover)),
          title:Text(tr('خلفية الغرفة','Room background')),
          subtitle:Text(tr('10 خلفيات مجانية','10 free backgrounds')),
          trailing:const Icon(Icons.chevron_right),
          onTap:() async {
            final picked=await showModalBottomSheet<String>(context:ctx,isScrollControlled:true,backgroundColor:_panel,builder:(sheet)=>SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
              Text(tr('اختر خلفية الغرفة','Choose room background'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
              const SizedBox(height:12),
              SizedBox(height:320,child:GridView.count(shrinkWrap:true,crossAxisCount:2,mainAxisSpacing:10,crossAxisSpacing:10,childAspectRatio:1.35,children:_roomBackgrounds.entries.map((entry)=>InkWell(onTap:()=>Navigator.pop(sheet,entry.key),child:ClipRRect(borderRadius:BorderRadius.circular(14),child:Stack(fit:StackFit.expand,children:[
                Image.network(entry.value,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:_panel,child:const Icon(Icons.image_not_supported))),
                if(backgroundKey==entry.key)const Align(alignment:Alignment.topRight,child:Padding(padding:EdgeInsets.all(8),child:Icon(Icons.check_circle,color:_gold))),
                Align(alignment:Alignment.bottomCenter,child:Container(width:double.infinity,color:Colors.black54,padding:const EdgeInsets.all(6),child:Text(entry.key.replaceAll('_',' ').toUpperCase(),textAlign:TextAlign.center,style:const TextStyle(fontSize:10,fontWeight:FontWeight.bold))))
              ])))).toList())),
              const SizedBox(height:8),
              TextButton(onPressed:()=>Navigator.pop(sheet,'default'),child:Text(tr('الخلفية الافتراضية','Default background')))
            ]))));
            if(picked!=null)ss(()=>backgroundKey=picked);
          },
        ),
        SwitchListTile(value:isPublic,onChanged:(v)=>ss(()=>isPublic=v),title:Text(tr('غرفة عامة','Public room'))),
        DropdownButtonFormField<String>(value:status,decoration:InputDecoration(labelText:tr('حالة الغرفة','Room status')),items:[DropdownMenuItem(value:'open',child:Text(tr('مفتوحة','Open'))),DropdownMenuItem(value:'closed',child:Text(tr('مغلقة','Closed')))],onChanged:(v)=>ss(()=>status=v??'open')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حفظ التغييرات','Save changes')))
      ]),
    )));
    if(saved==true){try{await data.updateRoomDetails(widget.room['id'],name:name.text,description:description.text,micCount:count,isPublic:isPublic,status:status,backgroundKey:backgroundKey=='default'?'aurora':backgroundKey);await refreshRoom();if(mounted)setState((){});}catch(e){notice(e.toString());}}
    name.dispose();description.dispose();
  }
  Future<void> manageMembers() async{
    await refreshRoom();
    if(!mounted)return;
    final members=List<Map<String,dynamic>>.from(widget.room['members'] as List? ?? const []);
    await showModalBottomSheet(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
      Text(tr('إدارة أعضاء الغرفة','Manage room members'),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
      const SizedBox(height:12),
      if(members.isEmpty)Text(tr('لا يوجد أعضاء حالياً.','No members yet.')),
      ...members.map((m){final profile=m['profile'] as Map<String,dynamic>?;final memberId=m['user_id'].toString();final memberName=(profile?['display_name']??'Member').toString();final role=(m['member_role']??'listener').toString();return ListTile(title:Text(memberName),subtitle:Text(role,style:const TextStyle(color:_muted)),trailing:PopupMenuButton<String>(onSelected:(action)async{
        try{
          if(action=='remove'){await data.removeRoomMember(widget.room['id'],memberId);}
          else if(action=='speaker'){final used=members.map((x)=>x['seat_number']).whereType<int>().toSet();int? free;for(var i=1;i<=micCount;i++){if(!used.contains(i)){free=i;break;}}if(free==null){notice(tr('كل مقاعد المايك مشغولة.','All microphone seats are occupied.'));return;}await data.updateRoomMember(widget.room['id'],memberId,role:'speaker',seatNumber:free);}
          else if(action=='moderator'){await data.updateRoomMember(widget.room['id'],memberId,role:'moderator');}
          else if(action=='listener'){await data.updateRoomMember(widget.room['id'],memberId,role:'listener');}
          await refreshRoom();if(mounted){Navigator.pop(ctx);manageMembers();}
        }catch(e){notice(e.toString());}
      },itemBuilder:(_)=>[PopupMenuItem(value:'speaker',child:Text(tr('منح المايك','Make speaker'))),PopupMenuItem(value:'moderator',child:Text(tr('تعيين مشرف','Make moderator'))),PopupMenuItem(value:'listener',child:Text(tr('إزالة صلاحية المايك','Remove speaker role'))),PopupMenuItem(value:'remove',child:Text(tr('إزالة من الغرفة','Remove member')))]));}),
      const SizedBox(height:8),TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close')))
    ]))));
  }
  Future<void> takeSeat(int n) async{
    if(busy)return;setState(()=>busy=true);
    try{await Supabase.instance.client.rpc('take_room_seat',params:{'p_room_id':widget.room['id'],'p_seat_number':n});await refreshRoom();await connectAudio(enableMic:true);if(audioError==null)notice(tr('تم حجز المقعد وتشغيل المايك.','Seat reserved and microphone enabled.'));}
    catch(e){notice(tr('المقعد غير متاح أو محجوز.','Seat unavailable or already taken.'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> sendGift() async{
    try{
      final members=List<Map<String,dynamic>>.from(widget.room['members'] as List? ?? const []).where((m)=>m['user_id']!=uid).toList();
      if(members.isEmpty){notice(tr('لا يوجد أعضاء آخرون في الغرفة حالياً.','No other room members yet.'));return;}
      final gifts=await Supabase.instance.client.from('gifts').select('id,name,coin_price').eq('is_active',true).order('sort_order');
      if(gifts.isEmpty){notice(tr('لا توجد هدايا متاحة حالياً.','No gifts are available.'));return;}
      String recipient=members.first['user_id'].toString();
      final chosen=await showModalBottomSheet<Map<String,dynamic>>(context:context,backgroundColor:_panel,isScrollControlled:true,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(tr('إرسال هدية','Send a gift'),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
        DropdownButtonFormField<String>(value:recipient,decoration:InputDecoration(labelText:tr('المستلم','Recipient')),items:members.map((m){final p=m['profile'] as Map<String,dynamic>?;return DropdownMenuItem(value:m['user_id'].toString(),child:Text((p?['display_name']??'Member').toString()));}).toList(),onChanged:(v)=>ss(()=>recipient=v??recipient)),
        const SizedBox(height:10),
        ...List<Map<String,dynamic>>.from(gifts).map((g)=>ListTile(leading:const Icon(Icons.card_giftcard,color:_gold),title:Text(g['name'].toString()),trailing:Text(g['coin_price'].toString()+' coins',style:const TextStyle(color:_gold)),onTap:()=>Navigator.pop(ctx,{'recipient':recipient,'gift':g['id']}))),
      ])))));
      if(chosen==null)return;
      await Supabase.instance.client.rpc('send_gift',params:{'p_recipient_id':chosen['recipient'],'p_gift_id':chosen['gift'],'p_quantity':1,'p_room_id':widget.room['id']});
      notice(tr('تم إرسال الهدية.','Gift sent.'));
    }catch(e){notice(e.toString());}
  }
  Future<void> toggleMic() async{if(micOn){try{await VoiceAudioService.instance.setMicrophoneEnabled(false);if(mounted)setState(()=>micOn=false);}catch(e){notice(e.toString());}}else{await connectAudio(enableMic:true);if(audioError!=null)notice(audioError!);}}
  Future<void> leave() async{try{await VoiceAudioService.instance.disconnect();await data.leaveRoom(widget.room['id']);}catch(_){}if(mounted)Navigator.pop(context);}
  @override void dispose(){if(roomChannel!=null)Supabase.instance.client.removeChannel(roomChannel!);VoiceAudioService.instance.disconnect();super.dispose();}
  void notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  @override Widget build(BuildContext context){
    final count=micCount; final members=List<Map<String,dynamic>>.from(widget.room['members'] as List? ?? const []); final seats=<int,Map<String,dynamic>>{}; for(final m in members){final n=m['seat_number'];if(n is int)seats[n]=m;}
    return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:_bg,appBar:AppBar(backgroundColor:_bg,title:Text(widget.room['name']??''),actions:[IconButton(onPressed:refreshRoom,icon:const Icon(Icons.refresh)),if(widget.isOwner)IconButton(onPressed:manageMembers,icon:const Icon(Icons.people_alt)),if(widget.isOwner)IconButton(onPressed:manageSettings,icon:const Icon(Icons.settings))]),
      body:Column(children:[
        if(audioError!=null)Padding(padding:const EdgeInsets.fromLTRB(18,8,18,0),child:Row(children:[Expanded(child:Text(tr('الصوت غير متصل: ','Audio not connected: ')+audioError!,style:const TextStyle(color:Colors.orangeAccent,fontSize:11))),TextButton(onPressed:()=>connectAudio(),child:Text(tr('إعادة الاتصال','Retry')))])),
        Container(width:double.infinity,margin:const EdgeInsets.all(18),padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),image:DecorationImage(image:NetworkImage(_roomBackgrounds[widget.room['background_key']?.toString()]??_roomBackgrounds['aurora']!),fit:BoxFit.cover),gradient:const LinearGradient(colors:[Color(0xCC15112F),Color(0xAA192B49)])),foregroundDecoration:BoxDecoration(borderRadius:BorderRadius.circular(22),color:Colors.black.withOpacity(.42)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(widget.room['description']??''),const SizedBox(height:10),Text(tr('مقاعد المايك: ','Microphone seats: ')+count.toString(),style:const TextStyle(color:_gold,fontWeight:FontWeight.bold))])),
        Expanded(child:GridView.builder(padding:const EdgeInsets.all(18),itemCount:count,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:4,crossAxisSpacing:12,mainAxisSpacing:16,childAspectRatio:.8),itemBuilder:(c,i){final no=i+1;final member=seats[no];final p=member?['profile'] as Map<String,dynamic>?;final name=p?['display_name']?.toString()??tr('مقعد فارغ','Empty seat');return InkWell(onTap:member==null?()=>takeSeat(no):null,child:Column(children:[Container(width:58,height:58,decoration:BoxDecoration(color:member==null?_panel:_purple.withOpacity(.25),borderRadius:BorderRadius.circular(18),border:Border.all(color:member==null?_purple:_gold)),child:Icon(member==null?Icons.add:Icons.person,color:member==null?_gold:Colors.white)),const SizedBox(height:6),Text(name, maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:_muted,fontSize:10))]));})),
        Padding(padding:const EdgeInsets.all(18),child:Row(children:[Expanded(child:FilledButton.icon(onPressed:audioReady&&hasSeat?toggleMic:null,icon:Icon(micOn?Icons.mic:Icons.mic_off),label:Text(micOn?tr('إيقاف المايك','Mute mic'):tr('تشغيل المايك','Turn on mic')))),IconButton(onPressed:sendGift,icon:const Icon(Icons.card_giftcard,color:_gold)),const SizedBox(width:4),IconButton.filledTonal(onPressed:leave,icon:const Icon(Icons.call_end)),if(widget.isOwner)IconButton(onPressed:manageMembers,icon:const Icon(Icons.people_alt,color:_gold)),if(widget.isOwner)IconButton(onPressed:manageSettings,icon:const Icon(Icons.tune,color:_gold))]))
      ])
    ));
  }
}
