import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:country_picker/country_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:livekit_client/livekit_client.dart';
import '../widgets/voice_room_layout.dart';
import '../services/app_data_service.dart';
import '../services/voice_audio_service.dart';

const _panel = Color(0xFF10091B), _purple = Color(0xFF7B2CE8), _gold = Color(0xFFFFD36A), _muted = Color(0xFFC4BBD9);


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
  const RoomsScreen({super.key, this.english = false, this.onNotifications, this.onSearch});
  final bool english;
  final VoidCallback? onNotifications, onSearch;
  @override State<RoomsScreen> createState() => _RoomsScreenState();
}
class _RoomsScreenState extends State<RoomsScreen> {
  final data = AppDataService.instance;
  List<Map<String,dynamic>> rooms = [], officialBanners = [];
  bool loading = true;
  String selectedCountry = 'ALL';
  String? error;
  String tr(String a,String b)=>widget.english?b:a;
  String get uid=>Supabase.instance.client.auth.currentUser!.id;
  Map<String,dynamic>? get mine { for(final r in rooms){if(r['owner_id']==uid)return r;} return null; }
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState(()=>loading=true);
    try {
      final result=await data.fetchRooms();
      List<Map<String,dynamic>> banners=[];
      try{banners=await data.fetchCommunityBanners();}catch(_){}
      if(mounted)setState((){
        rooms=result;
        officialBanners=banners.where((b)=>b['banner_type']=='official'&&b['status']=='published').toList();
      });
    } catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  void notice(String s,{bool isError=false}){if(mounted){final errorColor=Theme.of(context).colorScheme.error;ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor:isError?errorColor:null,content:Text(s)));}}
  Future<void> createRoom() async {
    if(mine!=null){notice(tr('لديك غرفة واحدة بالفعل.','You already have one room.'));return;}
    final n=TextEditingController(), d=TextEditingController(); int m=30; String category='chat';
    final ok=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(c)=>StatefulBuilder(builder:(c,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(c).viewInsets.bottom+24),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(tr('إنشاء غرفة صوتية','Create voice room'),style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
        const SizedBox(height:14),TextField(controller:n,maxLength:50,decoration:InputDecoration(labelText:tr('اسم الغرفة','Room name'))),
        TextField(controller:d,maxLength:300,decoration:InputDecoration(labelText:tr('الوصف','Description'))),
        const SizedBox(height:10),
        DropdownButtonFormField<String>(
          value:category,
          decoration:InputDecoration(labelText:tr('تصنيف الغرفة','Room category')),
          items:[
            DropdownMenuItem(value:'chat',child:Text(tr('دردشة','Chat'))),
            DropdownMenuItem(value:'music',child:Text(tr('موسيقى','Music'))),
            DropdownMenuItem(value:'games',child:Text(tr('ألعاب','Games'))),
            DropdownMenuItem(value:'social',child:Text(tr('تعارف','Social'))),
          ],
          onChanged:(value){if(value!=null)ss(()=>category=value);},
        ),
        const SizedBox(height:10),
        Text(tr('عدد المايكات: ','Microphones: ')+m.toString()),
        Slider(value:m.toDouble(),min:1,max:30,divisions:29,activeColor:_gold,onChanged:(v)=>ss(()=>m=v.round())),
        FilledButton(onPressed:()=>n.text.trim().length>=2?Navigator.pop(c,true):null,child:Text(tr('إنشاء','Create')))
      ]))));
    if(ok==true){try{await data.createRoom(name:n.text,description:d.text,micCount:m,category:category);await load();}catch(e){notice(e.toString(),isError:true);}}
    n.dispose();d.dispose();
  }
  Future<void> deleteRoom(Map<String,dynamic> r) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(backgroundColor:_panel,title:Text(tr('حذف الغرفة؟','Delete room?')),content:Text(tr('سيتم حذف الغرفة نهائياً.','This room will be deleted.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(c,true),style:FilledButton.styleFrom(backgroundColor:Theme.of(c).colorScheme.error,foregroundColor:Theme.of(c).colorScheme.onError),child:Text(tr('حذف','Delete')))]));
    if(ok==true){try{await data.deleteRoom(r['id']);await load();}catch(e){notice(e.toString(),isError:true);}}
  }
  Future<void> enter(Map<String,dynamic> r) async {
    String? code;
    if(r['is_locked']==true && r['owner_id']!=uid){
      final controller=TextEditingController();
      final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        backgroundColor:_panel,
        title:Text(tr('الروم مقفل 🔒','Locked room 🔒')),
        content:TextField(controller:controller,obscureText:true,keyboardType:TextInputType.visiblePassword,decoration:InputDecoration(labelText:tr('أدخل رمز الروم','Enter room code'))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('دخول','Enter')))]
      ));
      if(accepted!=true){controller.dispose();return;}
      code=controller.text;controller.dispose();
    }
    try{await data.joinRoom(r['id'],accessCode:code);final fresh=await data.fetchRooms();final updated=fresh.firstWhere((x)=>x['id']==r['id']);if(!mounted)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>VoiceRoomScreen(room:updated,english:widget.english,isOwner:r['owner_id']==uid)));await load();}
    catch(e){notice(e.toString().contains('ROOM_CODE_REQUIRED')?tr('رمز الروم غير صحيح.','Incorrect room code.'):e.toString(),isError:true);}
  }
  @override Widget build(BuildContext context){
    final my=mine;
    final countryCodes=rooms.map((r)=>(r['owner'] as Map<String,dynamic>?)?['country_iso']?.toString().toUpperCase()??'').where((v)=>v.length==2).toSet().toList()..sort();
    final visibleRooms=selectedCountry=='ALL'?rooms:rooms.where((r)=>((r['owner'] as Map<String,dynamic>?)?['country_iso']??'').toString().toUpperCase()==selectedCountry).toList();
    return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(backgroundColor:Theme.of(context).scaffoldBackgroundColor,title:Text(tr('الرومات الصوتية','Voice rooms')),actions:[IconButton(tooltip:tr('الإشعارات','Notifications'),onPressed:widget.onNotifications,icon:const Icon(Icons.notifications_none_rounded)),IconButton(tooltip:tr('البحث','Search'),onPressed:widget.onSearch??_searchRooms,icon:const Icon(Icons.search_rounded)),IconButton(onPressed:load,icon:const Icon(Icons.refresh_rounded))]),
      floatingActionButton:FloatingActionButton.extended(onPressed:loading?null:createRoom,backgroundColor:_purple,icon:const Icon(Icons.add),label:Text(tr('إنشاء غرفة','Create room'))),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error!,textAlign:TextAlign.center,style:TextStyle(color:Theme.of(context).colorScheme.error)),TextButton(onPressed:load,child:Text(tr('إعادة المحاولة','Retry')))])):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(18),children:[
        if(officialBanners.isNotEmpty)...[
          SizedBox(height:154,child:PageView.builder(
            itemCount:officialBanners.length,
            itemBuilder:(context,index){
              final banner=officialBanners[index];
              return Padding(padding:const EdgeInsets.only(right:4,left:4,bottom:4),child:ClipRRect(
                borderRadius:BorderRadius.circular(22),
                child:Stack(fit:StackFit.expand,children:[
                  Image.network(banner['image_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:Color(0xFF30234F))),
                  const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.transparent,Color(0xDD0D0A1A)]))),
                  Positioned(right:14,left:14,bottom:12,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(banner['title'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w900)),
                    if((banner['caption']??'').toString().isNotEmpty)Text(banner['caption'].toString(),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:10)),
                  ])),
                  Positioned(top:10,right:10,child:Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),decoration:BoxDecoration(color:const Color(0xCC211638),borderRadius:BorderRadius.circular(20)),child:Text(tr('إعلان رسمي','Official ad'),style:const TextStyle(color:Color(0xFFFFD36E),fontSize:9,fontWeight:FontWeight.bold)))),
                ]),
              ));
            },
          )),
          const SizedBox(height:14),
        ],
        Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF40347E),Color(0xFF192B49)])),child:Text(tr('مساحتك الصوتية 🎙️ اختر من 1 إلى 30 مقعداً للمايك.','Your voice space 🎙️ Choose 1 to 30 microphone seats.'),style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold))),
        if(my!=null)...[const SizedBox(height:20),Text(tr('غرفتي','My room'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),roomTile(my,true,()=>enter(my),()=>deleteRoom(my))],
        const SizedBox(height:20),Text(tr('اختر الدولة','Choose a country'),style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
        const SizedBox(height:9),SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,children:[
          Padding(padding:const EdgeInsets.only(left:6,right:6),child:ChoiceChip(label:Text(tr('الكل','All')),selected:selectedCountry=='ALL',onSelected:(_)=>setState(()=>selectedCountry='ALL'))),
          ...countryCodes.map((iso){final country=CountryParser.parseCountryCode(iso);return Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:ChoiceChip(label:Text('${country.flagEmoji} ${country.name}'),selected:selectedCountry==iso,onSelected:(_)=>setState(()=>selectedCountry=iso)));})
        ])),
        const SizedBox(height:18),Text(tr('الغرف المتاحة','Available rooms'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        ...visibleRooms.where((r)=>r['owner_id']!=uid).map((r)=>roomTile(r,false,()=>enter(r),null)),
        if(visibleRooms.where((r)=>r['owner_id']!=uid).isEmpty)Padding(padding:const EdgeInsets.all(24),child:Text(tr('لا توجد غرف في هذه الدولة حالياً.','No rooms in this country yet.'),textAlign:TextAlign.center,style:const TextStyle(color:_muted)))
      ]))
    ));
  }
  Future<void> _searchRooms() async{
    final controller=TextEditingController();
    String query='';
    await showModalBottomSheet(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(18,18,18,MediaQuery.of(ctx).viewInsets.bottom+18),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(tr('البحث عن غرفة','Search rooms'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        const SizedBox(height:10),
        TextField(controller:controller,autofocus:true,onChanged:(v)=>ss(()=>query=v),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr('اسم الروم أو ID الروم','Room name or room ID'))),
        const SizedBox(height:10),
        SizedBox(height:300,child:ListView(children:rooms.where((r){
          final q=query.trim().toLowerCase();
          return q.isEmpty||r['name'].toString().toLowerCase().contains(q)||r['id'].toString().toLowerCase().contains(q);
        }).map((r)=>ListTile(title:Text(r['name'].toString()),subtitle:Text('ID: ${r['id']}'),onTap:(){Navigator.pop(ctx);enter(r);})).toList())),
      ]),
    )));
    controller.dispose();
  }
  Widget roomTile(Map<String,dynamic> r,bool own,VoidCallback tap,VoidCallback? del){
    final owner=r['owner'] as Map<String,dynamic>?;
    final cover=r['cover_url']?.toString();
    final fallback=_roomBackgrounds[r['background_key']?.toString()??'aurora']??_roomBackgrounds['aurora']!;
    final count=(r['members'] as List? ?? const []).length;
    final micCount=(r['mic_count'] as num?)?.toInt()??8;
    final locked=r['is_locked']==true;
    return Padding(
      padding:const EdgeInsets.only(bottom:12),
      child:InkWell(onTap:tap,borderRadius:BorderRadius.circular(20),child:ClipRRect(
        borderRadius:BorderRadius.circular(20),
        child:SizedBox(height:154,child:Stack(fit:StackFit.expand,children:[
          Image.network(cover!=null&&cover.isNotEmpty?cover:fallback,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:Color(0xFF292344))),
          const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0x22000000),Color(0xEE0A0918)]))),
          Positioned(top:10,right:10,child:Row(children:[
            if(locked)Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),decoration:BoxDecoration(color:Colors.black45,borderRadius:BorderRadius.circular(16)),child:const Icon(Icons.lock_rounded,color:_gold,size:14)),
            if(own)PopupMenuButton<String>(onSelected:(v){if(v=='delete')del?.call();},itemBuilder:(_)=>[PopupMenuItem(value:'delete',child:Text(tr('حذف الغرفة','Delete room'),style:TextStyle(color:Theme.of(context).colorScheme.error)))],icon:const Icon(Icons.more_vert,color:Colors.white)),
          ])),
          Positioned(left:12,bottom:12,right:12,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
              Text(r['name']?.toString()??'',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w900)),
              if((r['description']??'').toString().trim().isNotEmpty)Text(r['description'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:10)),
              const SizedBox(height:6),
              Row(children:[
                if(owner?['avatar_url']!=null)CircleAvatar(radius:9,backgroundImage:NetworkImage(owner!['avatar_url'].toString())),
                const SizedBox(width:5),
                Flexible(child:Text((owner?['display_name']??'Member').toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:9))),
                const SizedBox(width:10),
                const Icon(Icons.people_alt_rounded,color:Color(0xFF8DE2D6),size:12),
                const SizedBox(width:3),Text(count.toString(),style:const TextStyle(color:Colors.white,fontSize:9)),
                const SizedBox(width:9),
                const Icon(Icons.mic_rounded,color:_gold,size:12),
                const SizedBox(width:3),Text(micCount.toString(),style:const TextStyle(color:Colors.white,fontSize:9)),
              ]),
            ])),
            const SizedBox(width:8),
            if(!own)FilledButton(onPressed:tap,style:FilledButton.styleFrom(backgroundColor:_purple,foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:15,vertical:9),minimumSize:const Size(0,34)),child:Text(tr('دخول','Join'),style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold))),
          ])),
        ])),
      )),
    );
  }
}

class VoiceRoomScreen extends StatefulWidget {
  const VoiceRoomScreen({super.key,required this.room,required this.english,required this.isOwner});
  final Map<String,dynamic> room; final bool english,isOwner;
  @override State<VoiceRoomScreen> createState()=>_VoiceRoomScreenState();
}
class _VoiceRoomScreenState extends State<VoiceRoomScreen>{
  final data=AppDataService.instance; final chatInput=TextEditingController();
  bool busy=false, audioReady=false, micOn=false, following=false, sendingChat=false, favorite=false, _didLeave=false; int followerCount=0;
  String? audioError; RealtimeChannel? roomChannel;
  Room? _observedLiveKitRoom;
  Set<String> activeSpeakerIds = <String>{};
  int roomPoints = 0;
  late final Stream<List<Map<String,dynamic>>> roomMessages;
  @override void initState(){super.initState();roomMessages=data.roomMessagesStream(widget.room['id'].toString());roomChannel=Supabase.instance.client.channel('room-members-'+widget.room['id'].toString()).onPostgresChanges(event:PostgresChangeEvent.all,schema:'public',table:'room_members',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'room_id',value:widget.room['id']),callback:(payload){refreshRoom();}).subscribe();connectAudio();loadFollow();loadRoomPoints();}
  @override void dispose(){if(!_didLeave)unawaited(data.leaveRoom(widget.room['id'].toString()));_detachLiveKitListener();chatInput.dispose();if(roomChannel!=null)Supabase.instance.client.removeChannel(roomChannel!);VoiceAudioService.instance.disconnect();super.dispose();}
  Future<void> loadFollow()async{try{final value=await data.isFollowingRoom(widget.room['id']);final count=await data.roomFollowerCount(widget.room['id']);final fav=await Supabase.instance.client.from('room_favorites').select('room_id').eq('room_id',widget.room['id']).eq('user_id',uid).maybeSingle();if(mounted)setState((){following=value;followerCount=count;favorite=fav!=null;});}catch(_){}}
  Future<void> toggleFollow()async{final next=!following;try{await data.followRoom(widget.room['id'],next);final count=await data.roomFollowerCount(widget.room['id']);if(mounted)setState((){following=next;followerCount=count;});notice(next?tr('أصبحت تتابع الروم.','You are following this room.'):tr('تم إلغاء متابعة الروم.','Room unfollowed.'));}catch(e){notice(e.toString(),isError:true);}}
  Future<void> shareRoomInvite()async{
    final roomId=widget.room['id']?.toString()??'';
    final roomName=widget.room['name']?.toString()??'Alfredo Chat';
    await Clipboard.setData(ClipboardData(text:'انضم إلى غرفة $roomName في Alfredo Chat\\nRoom ID: $roomId'));
    notice(tr('تم نسخ دعوة الغرفة.','Room invite copied.'));
  }
  Future<void> showMoreRoomTools()async{
    await showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
      ListTile(leading:Icon(favorite?Icons.favorite:Icons.favorite_border,color:_gold),title:Text(favorite?tr('إزالة من المفضلة','Remove favorite'):tr('إضافة للمفضلة','Add to favorites')),onTap:()async{Navigator.pop(ctx);try{await data.toggleRoomFavorite(widget.room['id'],!favorite);if(mounted)setState(()=>favorite=!favorite);}catch(e){notice(e.toString(),isError:true);}}),
      ListTile(leading:const Icon(Icons.leaderboard,color:_gold),title:Text(tr('أكثر الداعمين','Top supporters')),onTap:(){Navigator.pop(ctx);showTopSupporters();}),
      if(widget.isOwner||myStaffRole=='assistant')ListTile(leading:const Icon(Icons.history,color:_gold),title:Text(tr('سجل نشاط الروم','Room activity log')),onTap:(){Navigator.pop(ctx);showRoomLog();}),
      if(widget.isOwner)ListTile(leading:const Icon(Icons.emoji_events,color:_gold),title:Text(tr('إنشاء تحدٍ','Create challenge')),onTap:(){Navigator.pop(ctx);createRoomChallenge();}),
    ])));
  }
  Future<void> showTopSupporters()async{
    try{final rows=await Supabase.instance.client.from('gift_events').select('sender_id,total_coins').eq('room_id',widget.room['id']);final totals=<String,int>{};for(final row in rows){final id=row['sender_id'].toString();totals[id]=(totals[id]??0)+(row['total_coins'] as num).toInt();}final sorted=totals.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));final ids=sorted.take(20).map((e)=>e.key).toList();final people=ids.isEmpty?[]:await Supabase.instance.client.from('member_directory').select('user_id,display_name,support_level').inFilter('user_id',ids);final names={for(final p in people)p['user_id'].toString():p};if(!mounted)return;showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[Padding(padding:const EdgeInsets.all(16),child:Text(tr('أكثر الداعمين للروم','Top room supporters'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))),...sorted.take(20).map((e)=>ListTile(leading:const Icon(Icons.diamond,color:_gold),title:Text((names[e.key]?['display_name']??e.key.substring(0,8)).toString()),subtitle:Text('Support Lv. ${names[e.key]?['support_level']??1}'),trailing:Text('${e.value} 💎')))])));}catch(e){notice(e.toString(),isError:true);}
  }
  Future<void> showRoomLog()async{
    try{final rows=await Supabase.instance.client.from('room_activity_log').select('event_type,details,created_at,user_id').eq('room_id',widget.room['id']).order('created_at',ascending:false).limit(80);if(!mounted)return;showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[Padding(padding:const EdgeInsets.all(16),child:Text(tr('سجل نشاط الروم','Room activity log'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))),...rows.map((e)=>ListTile(leading:const Icon(Icons.history,color:_gold),title:Text(e['event_type'].toString()),subtitle:Text(e['details']?.toString()??''),trailing:Text(e['created_at'].toString().substring(0,16),style:const TextStyle(fontSize:9))))])));}catch(e){notice(e.toString(),isError:true);}
  }
  Future<void> createRoomChallenge()async{
    final title=TextEditingController(),description=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تحدي جديد','New challenge')),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:InputDecoration(labelText:tr('عنوان التحدي','Challenge title'))),TextField(controller:description,decoration:InputDecoration(labelText:tr('الوصف','Description')))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('إنشاء','Create')))]));if(ok==true&&title.text.trim().length>=2){try{await Supabase.instance.client.from('room_challenges').insert({'room_id':widget.room['id'],'title':title.text.trim(),'description':description.text.trim(),'created_by':uid});notice(tr('تم إنشاء التحدي.','Challenge created.'));}catch(e){notice(e.toString(),isError:true);}}title.dispose();description.dispose();
  }
  Future<void> sendRoomText()async{if(chatInput.text.trim().isEmpty||sendingChat)return;final value=chatInput.text;chatInput.clear();setState(()=>sendingChat=true);try{await data.sendRoomMessage(widget.room['id'],value);}catch(e){notice(e.toString(),isError:true);}finally{if(mounted)setState(()=>sendingChat=false);}}
  Future<void> _micStateQueue = Future<void>.value();
  bool _pttPressed = false;
  void pushToTalk(bool enabled) {
    if (!hasSeat || !audioReady || !canUseMic || _pttPressed == enabled) return;
    _pttPressed = enabled;
    if (mounted) setState(() {});
    _micStateQueue = _micStateQueue.then((_) async {
      if (!audioReady || !hasSeat) return;
      await VoiceAudioService.instance.setMicrophoneEnabled(enabled);
      await data.setRoomMicMuted(widget.room['id'], !enabled);
      if (mounted) setState(() => micOn = enabled);
    }).catchError((Object e) {
      if (mounted) {
        setState(() {
          _pttPressed = false;
          micOn = false;
        });
        notice(e.toString());
      }
    });
  }

  void showMemberInfo(Map<String, dynamic> member, int seatNumber) {
    final profile = Map<String, dynamic>.from(member['profile'] as Map? ?? const {});
    final name = profile['display_name']?.toString() ?? tr('عضو Alfredo', 'Alfredo member');
    final avatar = profile['avatar_url']?.toString();
    final userCode = profile['user_code']?.toString() ?? '—';
    final staffRole = (member['staff_role'] ?? 'member').toString();
    final supportLevel = profile['support_level'] ?? 1;
    final vipLevel = profile['vip_level'] ?? 1;
    final memberId = member['user_id']?.toString() ?? '';
    final isAdminMuted = member['admin_muted'] == true;
    final canManageTarget = canManageMembers && memberId != uid &&
        (widget.isOwner || staffRole == 'member');
    showModalBottomSheet(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width:42,height:4,decoration:BoxDecoration(
                color:Colors.white24,borderRadius:BorderRadius.circular(8))),
              const SizedBox(height:18),
              Container(
                padding:const EdgeInsets.all(3),
                decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(
                  color:vipLevel is num && vipLevel>1?_gold:_purple,width:2)),
                child:CircleAvatar(
                  radius:39,
                  backgroundColor:_purple.withOpacity(.25),
                  backgroundImage:avatar!=null&&avatar.isNotEmpty?NetworkImage(avatar):null,
                  child:avatar==null||avatar.isEmpty?const Icon(Icons.person,color:_gold,size:36):null,
                ),
              ),
              const SizedBox(height:10),
              Text(name,style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
              const SizedBox(height:5),
              Text('ID: $userCode',style:const TextStyle(color:_gold,fontSize:12)),
              const SizedBox(height:16),
              _memberInfoRow(Icons.mic,tr('مقعد المايك','Microphone seat'),seatNumber.toString()),
              _memberInfoRow(Icons.diamond_rounded,tr('مستوى الدعم','Support level'),supportLevel.toString()),
              _memberInfoRow(Icons.workspace_premium_rounded,'VIP',vipLevel.toString()),
              _memberInfoRow(Icons.crop_free_rounded,tr('إطار الصورة','Profile frame'),(profile['profile_frame']??'default').toString()),
              _memberInfoRow(Icons.shield_outlined,tr('رتبة الغرفة','Room role'),staffRole),
              _memberInfoRow(isAdminMuted?Icons.mic_off:Icons.mic,
                tr('حالة الكتم الإداري','Admin mute'),
                isAdminMuted?tr('مكتوم إدارياً','Muted by staff'):tr('غير مكتوم','Not muted')),
              if((profile['country_iso']??'').toString().isNotEmpty)
                _memberInfoRow(Icons.flag_outlined,tr('الدولة','Country'),profile['country_iso'].toString().toUpperCase()),
              if((profile['bio']??'').toString().trim().isNotEmpty)...[
                const SizedBox(height:10),
                Text(profile['bio'].toString(),textAlign:TextAlign.center,style:const TextStyle(color:_muted)),
              ],
              if(canManageTarget)...[
                const SizedBox(height:16),
                Wrap(spacing:8,runSpacing:8,alignment:WrapAlignment.center,children:[
                  OutlinedButton.icon(
                    onPressed:(){Navigator.pop(ctx);moderateMember(memberId,'remove_mic');},
                    icon:const Icon(Icons.mic_off_rounded,size:17),
                    label:Text(tr('إنزال من المايك','Remove mic')),
                  ),
                  FilledButton.tonalIcon(
                    onPressed:(){Navigator.pop(ctx);moderateMember(memberId,isAdminMuted?'unmute':'mute');},
                    icon:Icon(isAdminMuted?Icons.mic_rounded:Icons.volume_off_rounded,size:17),
                    label:Text(isAdminMuted?tr('فك الكتم','Unmute'):tr('كتم العضو','Mute')),
                  ),
                  FilledButton.icon(
                    style:FilledButton.styleFrom(backgroundColor:Theme.of(ctx).colorScheme.error,foregroundColor:Theme.of(ctx).colorScheme.onError),
                    onPressed:()async{
                      Navigator.pop(ctx);
                      final duration=await chooseKickDuration();
                      if(duration!=null)await moderateMember(memberId,'kick',duration:duration==-1?null:duration);
                    },
                    icon:const Icon(Icons.person_remove_alt_1_rounded,size:17),
                    label:Text(tr('طرد','Kick')),
                  ),
                ]),
              ],
              const SizedBox(height:12),
              SizedBox(width:double.infinity,child:FilledButton(
                onPressed:()=>Navigator.pop(ctx),
                style:FilledButton.styleFrom(backgroundColor:_purple),
                child:Text(tr('إغلاق','Close')),
              )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(icon, color: _gold, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(color: _muted))),
        Text(value, style: const TextStyle(
          color: Colors.white, fontWeight: FontWeight.w600,
        )),
      ]),
    );
  }
  void _detachLiveKitListener(){final old=_observedLiveKitRoom;if(old!=null)old.removeListener(_onLiveKitRoomChanged);_observedLiveKitRoom=null;activeSpeakerIds=<String>{};}
  void _onLiveKitRoomChanged(){final room=_observedLiveKitRoom;if(room==null||!mounted)return;final next=room.activeSpeakers.map((p)=>p.identity).toSet();if(next.length!=activeSpeakerIds.length||!next.containsAll(activeSpeakerIds)){setState(()=>activeSpeakerIds=next);}}
  Future<void> connectAudio({bool enableMic=false}) async{
    if(mounted)setState(() {audioReady=false;micOn=false;});
    _detachLiveKitListener();
    try{
      await VoiceAudioService.instance.connect(widget.room['id'],enableMicrophone:enableMic);
      _observedLiveKitRoom=VoiceAudioService.instance.room;
      _observedLiveKitRoom?.addListener(_onLiveKitRoomChanged);
      _onLiveKitRoomChanged();
      if(mounted)setState(() {audioReady=true;audioError=null;micOn=enableMic;});
    }catch(e){if(mounted)setState(() {audioReady=false;audioError=e.toString();});}
  }
  Future<void> loadRoomPoints()async{
    try{
      final rows=await Supabase.instance.client.from('gift_events').select('total_coins').eq('room_id',widget.room['id']);
      final total=rows.fold<int>(0,(sum,row)=>sum+((row['total_coins'] as num?)?.toInt()??0));
      if(mounted)setState(()=>roomPoints=total);
    }catch(_){}
  }
  Future<void> refreshRoom() async{
    try{
      final list=await data.fetchRooms();
      final found=list.firstWhere((r)=>r['id']==widget.room['id']);
      final members=List<Map<String,dynamic>>.from(found['members'] as List? ?? const []);
      Map<String,dynamic>? me;
      for(final member in members){if(member['user_id']==uid){me=member;break;}}
      if(me==null&&!widget.isOwner&&!_didLeave){
        _didLeave=true;
        await VoiceAudioService.instance.disconnect();
        if(mounted){
          notice(tr('تم إخراجك من الغرفة.','You were removed from the room.'),isError:true);
          Navigator.of(context).maybePop();
        }
        return;
      }
      final forceMute=me?['admin_muted']==true ||
        (found['mic_locked']==true && (me?['staff_role']??'member')=='member' && !widget.isOwner);
      if(mounted)setState(()=>widget.room.addAll(found));
      if(forceMute && micOn){
        await VoiceAudioService.instance.setMicrophoneEnabled(false);
        if(mounted)setState(()=>micOn=false);
      }
      await loadRoomPoints();
    }catch(_){}
  }
  String tr(String a,String b)=>widget.english?b:a;
  String get uid=>Supabase.instance.client.auth.currentUser!.id;
  bool get hasSeat=>(widget.room['members'] as List? ?? const []).any((m)=>m is Map && m['user_id']==uid && m['seat_number']!=null);
  String get myStaffRole {
    for(final m in (widget.room['members'] as List? ?? const [])){
      if(m is Map && m['user_id']==uid) return (m['staff_role']??'member').toString();
    }
    return 'member';
  }
  bool get canManageMembers=>widget.isOwner||myStaffRole=='assistant'||myStaffRole=='moderator';
  bool get canUseMic {
    Map? me;
    for(final m in (widget.room['members'] as List? ?? const [])){
      if(m is Map && m['user_id']==uid){me=m;break;}
    }
    return me?['admin_muted']!=true &&
      !(widget.room['mic_locked']==true && myStaffRole=='member' && !widget.isOwner);
  }
  int get micCount=>widget.room['mic_count'] as int;
  Future<void> manageSettings() async{
    if(!widget.isOwner&&myStaffRole!='assistant')return;
    final name=TextEditingController(text:widget.room['name']?.toString()??'');
    final description=TextEditingController(text:widget.room['description']?.toString()??'');
    final welcome=TextEditingController(text:widget.room['welcome_message']?.toString()??'');
    final announcement=TextEditingController(text:widget.room['announcement']?.toString()??'');
    int count=micCount; String backgroundKey=widget.room['background_key']?.toString()??'aurora'; bool isPublic=widget.room['is_public']!=false; String status='open'; String effect=widget.room['entrance_effect']?.toString()??'none'; String frame=widget.room['mic_frame']?.toString()??'default';
    final saved=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(ctx).viewInsets.bottom+20),
      child:SizedBox(height:MediaQuery.of(ctx).size.height*.78,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(tr('إعدادات الغرفة','Room settings'),style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        TextField(controller:name,enabled:widget.isOwner,maxLength:50,decoration:InputDecoration(labelText:widget.isOwner?tr('اسم الغرفة','Room name'):tr('اسم الغرفة (لصاحب الروم فقط)','Room name (owner only)'))),
        TextField(controller:description,maxLength:300,decoration:InputDecoration(labelText:tr('الوصف','Description'))),
        TextField(controller:welcome,maxLength:180,decoration:InputDecoration(labelText:tr('رسالة الترحيب','Welcome message'))),
        TextField(controller:announcement,maxLength:180,decoration:InputDecoration(labelText:tr('الإعلان المثبت','Pinned announcement'))),
        if(widget.isOwner)ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.lock,color:_gold),title:Text(tr('رمز قفل الروم','Room access code')),subtitle:Text(widget.room['is_locked']==true?tr('القفل مفعل','Lock enabled'):tr('الروم مفتوح','Room is open')),onTap:()async{final code=TextEditingController();final ok=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تعيين رمز للروم','Set room code')),content:TextField(controller:code,obscureText:true,maxLength:12,decoration:InputDecoration(labelText:tr('4 إلى 12 خانة','4 to 12 characters'))),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(d,true),child:Text(tr('حفظ الرمز','Save code')))]));if(ok==true){try{await data.setRoomAccessCode(widget.room['id'],code.text);await refreshRoom();notice(tr('تم تفعيل قفل الروم.','Room lock enabled.'));}catch(e){notice(e.toString(),isError:true);}}code.dispose();}),
        if(widget.isOwner&&widget.room['is_locked']==true)TextButton.icon(onPressed:()async{try{await data.clearRoomAccessCode(widget.room['id']);await refreshRoom();notice(tr('تم إلغاء قفل الروم.','Room unlocked.'));}catch(e){notice(e.toString(),isError:true);}},icon:const Icon(Icons.lock_open),label:Text(tr('إلغاء القفل','Remove lock'))),
        if(widget.isOwner)ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.image,color:_gold),title:Text(tr('صورة الروم المستقلة','Separate room image')),subtitle:Text(tr('اختر صورة من جهازك','Choose from your device')),onTap:()async{final image=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);if(image!=null){try{await data.updateRoomCover(widget.room['id'],image.path);await refreshRoom();notice(tr('تم تحديث صورة الروم.','Room image updated.'));}catch(e){notice(e.toString(),isError:true);}}}),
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
        DropdownButtonFormField<String>(value:effect,decoration:InputDecoration(labelText:tr('مؤثر الدخول','Entrance effect')),items:['none','sparkle','gold','purple'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>ss(()=>effect=v??'none')),
        DropdownButtonFormField<String>(value:frame,decoration:InputDecoration(labelText:tr('إطار المايك','Microphone frame')),items:['default','gold','purple','diamond'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>ss(()=>frame=v??'default')),
        SwitchListTile(value:isPublic,onChanged:(v)=>ss(()=>isPublic=v),title:Text(tr('غرفة عامة','Public room'))),

        FilledButton.icon(onPressed:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:const Color(0xFF9B5CFF),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:15)),icon:const Icon(Icons.save_rounded),label:Text(tr('حفظ التغييرات','Save changes'),style:const TextStyle(fontWeight:FontWeight.bold)))
      ]))),
    )));
    if(saved==true){
      try{
        if(widget.isOwner){
          await data.updateRoomDetails(widget.room['id'],name:name.text,description:description.text,micCount:count,isPublic:isPublic,status:status,backgroundKey:backgroundKey=='default'?'aurora':backgroundKey);
          await Supabase.instance.client.from('rooms').update({'welcome_message':welcome.text.trim(),'announcement':announcement.text.trim(),'entrance_effect':effect,'mic_frame':frame}).eq('id',widget.room['id']).eq('owner_id',uid);
        }else{
          await Supabase.instance.client.rpc('update_room_settings_by_staff',params:{
            'p_room_id':widget.room['id'],'p_description':description.text.trim(),
            'p_welcome_message':welcome.text.trim(),'p_announcement':announcement.text.trim(),
            'p_mic_count':count,'p_is_public':isPublic,'p_background_key':backgroundKey=='default'?'aurora':backgroundKey,
            'p_entrance_effect':effect,'p_mic_frame':frame,
          });
        }
        await refreshRoom();if(mounted)setState((){});
      }catch(e){notice(e.toString(),isError:true);}
    }
    name.dispose();description.dispose();welcome.dispose();announcement.dispose();
  }
  Future<void> toggleRoomMicLock() async{
    final next=widget.room['mic_locked']!=true;
    try{
      await Supabase.instance.client.functions.invoke('livekit-room-control',body:{
        'room_id':widget.room['id'],'action':next?'mic_lock':'mic_unlock',
      });
      await refreshRoom();
      notice(next?tr('تم قفل المايكات.','Room microphones locked.'):tr('تم فتح المايكات.','Room microphones unlocked.'));
    }catch(e){notice(e.toString(),isError:true);}
  }
  Future<int?> chooseKickDuration() async{
    final choice=await showDialog<int>(context:context,builder:(ctx)=>AlertDialog(
      backgroundColor:_panel,
      title:Text(tr('مدة الطرد','Kick duration')),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        ListTile(title:Text(tr('5 دقائق','5 minutes')),onTap:()=>Navigator.pop(ctx,5)),
        ListTile(title:Text(tr('10 دقائق','10 minutes')),onTap:()=>Navigator.pop(ctx,10)),
        ListTile(title:Text(tr('ساعة واحدة','1 hour')),onTap:()=>Navigator.pop(ctx,60)),
        ListTile(title:Text(tr('24 ساعة','24 hours')),onTap:()=>Navigator.pop(ctx,1440)),
        ListTile(title:Text(tr('دائم','Permanent')),leading:const Icon(Icons.block,color:_gold),onTap:()=>Navigator.pop(ctx,-1)),
      ]),
    ));
    if(choice==null)return null;
    return choice==-1?-1:choice;
  }
  Future<void> moderateMember(String memberId,String action,{int? duration}) async{
    try{
      await Supabase.instance.client.functions.invoke('livekit-room-control',body:{
        'room_id':widget.room['id'],'user_id':memberId,'action':action,
        'duration_minutes':duration,'reason':'Room moderation',
      });
      await refreshRoom();
      notice(action=='kick'?tr('تم إخراج العضو من الروم.','Member removed from room.'):
        action=='mute'?tr('تم كتم العضو إدارياً.','Member muted by room staff.'):
        action=='unmute'?tr('تم إلغاء الكتم الإداري.','Room mute lifted.'):
        tr('تم إنزال العضو من المايك.','Member removed from microphone.'));
    }catch(e){notice(e.toString(),isError:true);}
  }
  Future<void> manageMembers() async{
    await refreshRoom();
    if(!mounted)return;
    final members=List<Map<String,dynamic>>.from(widget.room['members'] as List? ?? const []);
    await showModalBottomSheet(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:Padding(
      padding:const EdgeInsets.all(16),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(tr('إدارة أعضاء الغرفة','Manage room members'),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        if(members.isEmpty)Text(tr('لا يوجد أعضاء حالياً.','No members yet.')),
        ...members.where((m)=>m['user_id']!=uid).map((m){
          final profile=m['profile'] as Map<String,dynamic>?;
          final memberId=m['user_id'].toString();
          final memberName=(profile?['display_name']??'Member').toString();
          final staff=(m['staff_role']??'member').toString();
          final seat=m['seat_number'];
          return ListTile(
            leading:CircleAvatar(backgroundImage:(profile?['avatar_url']??'').toString().isNotEmpty?NetworkImage(profile!['avatar_url']):null,child:(profile?['avatar_url']??'').toString().isEmpty?const Icon(Icons.person):null),
            title:Text(memberName),
            subtitle:Text('${staff} • ${seat==null?tr('مستمع','Listener'):tr('على المايك','On mic')}',style:const TextStyle(color:_muted,fontSize:11)),
            trailing:PopupMenuButton<String>(
              onSelected:(action)async{
                Navigator.pop(ctx);
                if(action=='assistant'||action=='moderator'||action=='member'){
                  try{
                    await Supabase.instance.client.rpc('set_room_staff_role',params:{
                      'p_room_id':widget.room['id'],'p_user_id':memberId,'p_staff_role':action,
                    });
                    await refreshRoom();
                    notice(tr('تم تحديث رتبة العضو.','Member role updated.'));
                  }catch(e){notice(e.toString(),isError:true);}
                }else if(action=='mute'||action=='unmute'||action=='remove_mic'){
                  await moderateMember(memberId,action);
                }else if(action=='kick'){
                  final duration=await chooseKickDuration();
                  if(duration!=null)await moderateMember(memberId,'kick',duration:duration==-1?null:duration);
                }else if(action=='speaker'){
                  final used=members.map((x)=>x['seat_number']).whereType<int>().toSet();
                  int? free;for(var i=1;i<=micCount;i++){if(!used.contains(i)){free=i;break;}}
                  if(free==null){notice(tr('كل مقاعد المايك مشغولة.','All microphone seats are occupied.'));return;}
                  try{
                    await Supabase.instance.client.functions.invoke('livekit-room-control',body:{
                      'room_id':widget.room['id'],'user_id':memberId,'action':'assign_mic','seat_number':free,
                    });
                    await refreshRoom();
                  }catch(e){notice(e.toString(),isError:true);}
                }
              },
              itemBuilder:(_){
                final items=<PopupMenuEntry<String>>[];
                if(widget.isOwner){
                  if(staff!='assistant')items.add(PopupMenuItem(value:'assistant',child:Text(tr('تعيين مساعد','Make assistant'))));
                  if(staff!='moderator')items.add(PopupMenuItem(value:'moderator',child:Text(tr('تعيين مشرف','Make moderator'))));
                  if(staff!='member')items.add(PopupMenuItem(value:'member',child:Text(tr('إزالة رتبة الإشراف','Remove staff role'))));
                }else if(myStaffRole=='assistant'&&staff=='member'){
                  items.add(PopupMenuItem(value:'moderator',child:Text(tr('تعيين مشرف','Make moderator'))));
                }
                if(seat!=null)items.add(PopupMenuItem(value:'remove_mic',child:Text(tr('إنزال من المايك','Remove from mic'))));
                if(staff=='member'){
                  items.add(PopupMenuItem(value:m['admin_muted']==true?'unmute':'mute',child:Text(m['admin_muted']==true?tr('إلغاء الكتم الإداري','Unmute member'):tr('كتم العضو','Mute member'))));
                  items.add(PopupMenuItem(value:'kick',child:Text(tr('طرد مع تحديد المدة','Kick with duration'),style:TextStyle(color:Theme.of(ctx).colorScheme.error))));
                  if(seat==null)items.add(PopupMenuItem(value:'speaker',child:Text(tr('منح المايك','Give microphone'))));
                }
                return items;
              },
            ),
          );
        }),
        const SizedBox(height:8),
        TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close')))
      ]),
    )));
  }
  Future<void> takeSeat(int n) async{
    if(widget.room['mic_locked']==true&&myStaffRole=='member'&&!widget.isOwner){notice(tr('المايكات مقفلة حالياً.','Room microphones are locked.'),isError:true);return;}
    if(busy)return;setState(()=>busy=true);
    try{await Supabase.instance.client.rpc('take_room_seat',params:{'p_room_id':widget.room['id'],'p_seat_number':n});await refreshRoom();await connectAudio(enableMic:true);await data.setRoomMicMuted(widget.room['id'],false);if(audioError==null)notice(tr('تم حجز المقعد وتشغيل المايك.','Seat reserved and microphone enabled.'));}
    catch(e){notice(tr('المقعد غير متاح أو محجوز.','Seat unavailable or already taken.'),isError:true);}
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
      await loadRoomPoints();
    }catch(e){notice(e.toString(),isError:true);}
  }
  Future<void> toggleMic() async{
    if(!canUseMic&&!micOn){notice(tr('المايك مقفل من إدارة الروم.','Your microphone is locked by room staff.'),isError:true);return;}
    if(micOn){
      try{await VoiceAudioService.instance.setMicrophoneEnabled(false);await data.setRoomMicMuted(widget.room['id'],true);if(mounted)setState(()=>micOn=false);}
      catch(e){notice(e.toString(),isError:true);}
    }else{
      await connectAudio(enableMic:true);
      if(audioError!=null)notice(audioError!,isError:true);
      else{
        try{await data.setRoomMicMuted(widget.room['id'],false);}
        catch(e){await VoiceAudioService.instance.setMicrophoneEnabled(false);if(mounted)setState(()=>micOn=false);notice(e.toString(),isError:true);}
      }
    }
  }
  Future<void> leave() async{_didLeave=true;try{await VoiceAudioService.instance.disconnect();await data.leaveRoom(widget.room['id']);}catch(_){}if(mounted)Navigator.pop(context);}
  void notice(String s,{bool isError=false}){if(mounted){final errorColor=Theme.of(context).colorScheme.error;ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor:isError?errorColor:null,content:Text(s)));}}
  @override
  Widget build(BuildContext context) {
    return Localizations.override(
      context: context,
      locale: Locale(widget.english ? 'en' : 'ar'),
      child: VoiceRoomLayout(
        room: widget.room,
        members: List<Map<String,dynamic>>.from(widget.room['members'] as List? ?? const []),
        currentUserId: uid,
        messagesStream: roomMessages,
        chatController: chatInput,
        activeSpeakerIds: activeSpeakerIds,
        followerCount: followerCount,
        roomPoints: roomPoints,
        following: following,
        isOwner: widget.isOwner,
        hasSeat: hasSeat,
        micOn: micOn,
        audioReady: audioReady,
        english: widget.english,
        audioError: audioError,
        onRefresh: refreshRoom,
        onFollow: toggleFollow,
        onTakeSeat: takeSeat,
        onMemberTap: showMemberInfo,
        onSendChat: sendRoomText,
        onMicToggle: toggleMic,
        onHoldStart: () => pushToTalk(true),
        onHoldEnd: () => pushToTalk(false),
        onMore: showMoreRoomTools,
        onShare: shareRoomInvite,
        onGift: sendGift,
        onSettings: manageSettings,
        onManageMembers: manageMembers,
        onLeave: leave,
        onToggleMicLock: toggleRoomMicLock,
      ),
    );
  }

}
