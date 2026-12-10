import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:image_picker/image_picker.dart';
import 'package:country_picker/country_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/app_data_service.dart';
import '../services/voice_audio_service.dart';

const _bg = Color(0xFF050308), _panel = Color(0xFF100B18), _purple = Color(0xFFB65CFF), _gold = Color(0xFFFFD36E), _muted = Color(0xFFC6B9D3);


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
  String selectedCountry = 'ALL';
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
    catch(e){notice(e.toString().contains('ROOM_CODE_REQUIRED')?tr('رمز الروم غير صحيح.','Incorrect room code.'):e.toString());}
  }
  @override Widget build(BuildContext context){
    final my=mine;
    final countryCodes=rooms.map((r)=>(r['owner'] as Map<String,dynamic>?)?['country_iso']?.toString().toUpperCase()??'').where((v)=>v.length==2).toSet().toList()..sort();
    final visibleRooms=selectedCountry=='ALL'?rooms:rooms.where((r)=>((r['owner'] as Map<String,dynamic>?)?['country_iso']??'').toString().toUpperCase()==selectedCountry).toList();
    return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(backgroundColor:Theme.of(context).scaffoldBackgroundColor,title:Text(tr('الرومات الصوتية','Voice rooms')),actions:[IconButton(tooltip:tr('بحث عن عضو','Search member'),onPressed:()=>notice(tr('استخدم تبويب بحث ID من الصفحة الرئيسية.','Use Search ID from the home navigation.')),icon:const Icon(Icons.search)),IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      floatingActionButton:FloatingActionButton.extended(onPressed:loading?null:createRoom,backgroundColor:_purple,icon:const Icon(Icons.add),label:Text(tr('إنشاء غرفة','Create room'))),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error!,textAlign:TextAlign.center),TextButton(onPressed:load,child:Text(tr('إعادة المحاولة','Retry')))])):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(18),children:[
        Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF40347E),Color(0xFF192B49)])),child:Text(tr('مساحتك الصوتية 🎙️ اختر من 1 إلى 30 مقعداً للمايك.','Your voice space 🎙️ Choose 1 to 30 microphone seats.'),style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold))),
        if(my!=null)...[const SizedBox(height:20),Text(tr('غرفتي','My room'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),roomTile(my,true,()=>enter(my),()=>deleteRoom(my))],
        const SizedBox(height:20),Text(tr('اختر الدولة','Choose a country'),style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
        const SizedBox(height:9),SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,children:[
          Padding(padding:const EdgeInsets.only(left:6,right:6),child:ChoiceChip(label:Text(tr('الكل','All')),selected:selectedCountry=='ALL',onSelected:(_)=>setState(()=>selectedCountry='ALL'))),
          ...countryCodes.map((iso){final country=CountryParser.parseCountryCode(iso);return Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:ChoiceChip(label:Text('${country?.flagEmoji??'🌍'} ${country?.name??iso}'),selected:selectedCountry==iso,onSelected:(_)=>setState(()=>selectedCountry=iso)));})
        ])),
        const SizedBox(height:18),Text(tr('الغرف المتاحة','Available rooms'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        ...visibleRooms.where((r)=>r['owner_id']!=uid).map((r)=>roomTile(r,false,()=>enter(r),null)),
        if(visibleRooms.where((r)=>r['owner_id']!=uid).isEmpty)Padding(padding:const EdgeInsets.all(24),child:Text(tr('لا توجد غرف في هذه الدولة حالياً.','No rooms in this country yet.'),textAlign:TextAlign.center,style:const TextStyle(color:_muted)))
      ]))
    ));
  }
  Widget roomTile(Map<String,dynamic> r,bool own,VoidCallback tap,VoidCallback? del){
    final owner=r['owner'] as Map<String,dynamic>?;
    return Card(color:_panel,child:ListTile(onTap:tap,leading:r['cover_url']!=null?ClipRRect(borderRadius:BorderRadius.circular(10),child:Image.network(r['cover_url'],width:52,height:52,fit:BoxFit.cover)):const Icon(Icons.graphic_eq,color:_gold),title:Text(r['name']??''),subtitle:Text((r['description']??'')+' • '+(owner?['display_name']??'Member')+' • '+(r['mic_count']??8).toString()+' mics'),trailing:own?PopupMenuButton(itemBuilder:(_)=>[PopupMenuItem(value:'delete',child:Text(tr('حذف الغرفة','Delete room')))],onSelected:(_)=>del?.call()):const Icon(Icons.chevron_right)));
  }
}

class VoiceRoomScreen extends StatefulWidget {
  const VoiceRoomScreen({super.key,required this.room,required this.english,required this.isOwner});
  final Map<String,dynamic> room; final bool english,isOwner;
  @override State<VoiceRoomScreen> createState()=>_VoiceRoomScreenState();
}
class _VoiceRoomScreenState extends State<VoiceRoomScreen>{
  final data=AppDataService.instance; final chatInput=TextEditingController();
  bool busy=false, audioReady=false, micOn=false, following=false, sendingChat=false, favorite=false; int followerCount=0;
  String? audioError; RealtimeChannel? roomChannel;
  @override void initState(){super.initState();roomChannel=Supabase.instance.client.channel('room-members-'+widget.room['id'].toString()).onPostgresChanges(event:PostgresChangeEvent.all,schema:'public',table:'room_members',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'room_id',value:widget.room['id']),callback:(payload){refreshRoom();}).subscribe();connectAudio();loadFollow();}
  @override void dispose(){chatInput.dispose();if(roomChannel!=null)Supabase.instance.client.removeChannel(roomChannel!);VoiceAudioService.instance.disconnect();super.dispose();}
  Future<void> loadFollow()async{try{final value=await data.isFollowingRoom(widget.room['id']);final count=await data.roomFollowerCount(widget.room['id']);final fav=await Supabase.instance.client.from('room_favorites').select('room_id').eq('room_id',widget.room['id']).eq('user_id',uid).maybeSingle();if(mounted)setState((){following=value;followerCount=count;favorite=fav!=null;});}catch(_){}}
  Future<void> toggleFollow()async{final next=!following;try{await data.followRoom(widget.room['id'],next);final count=await data.roomFollowerCount(widget.room['id']);if(mounted)setState((){following=next;followerCount=count;});notice(next?tr('أصبحت تتابع الروم.','You are following this room.'):tr('تم إلغاء متابعة الروم.','Room unfollowed.'));}catch(e){notice(e.toString());}}
  Future<void> showMoreRoomTools()async{
    await showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
      ListTile(leading:Icon(favorite?Icons.favorite:Icons.favorite_border,color:_gold),title:Text(favorite?tr('إزالة من المفضلة','Remove favorite'):tr('إضافة للمفضلة','Add to favorites')),onTap:()async{Navigator.pop(ctx);try{await data.toggleRoomFavorite(widget.room['id'],!favorite);if(mounted)setState(()=>favorite=!favorite);}catch(e){notice(e.toString());}}),
      ListTile(leading:const Icon(Icons.leaderboard,color:_gold),title:Text(tr('أكثر الداعمين','Top supporters')),onTap:(){Navigator.pop(ctx);showTopSupporters();}),
      if(widget.isOwner)ListTile(leading:const Icon(Icons.history,color:_gold),title:Text(tr('سجل نشاط الروم','Room activity log')),onTap:(){Navigator.pop(ctx);showRoomLog();}),
      if(widget.isOwner)ListTile(leading:const Icon(Icons.emoji_events,color:_gold),title:Text(tr('إنشاء تحدٍ','Create challenge')),onTap:(){Navigator.pop(ctx);createRoomChallenge();}),
    ])));
  }
  Future<void> showTopSupporters()async{
    try{final rows=await Supabase.instance.client.from('gift_events').select('sender_id,total_coins').eq('room_id',widget.room['id']);final totals=<String,int>{};for(final row in rows){final id=row['sender_id'].toString();totals[id]=(totals[id]??0)+(row['total_coins'] as num).toInt();}final sorted=totals.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));final ids=sorted.take(20).map((e)=>e.key).toList();final people=ids.isEmpty?[]:await Supabase.instance.client.from('member_directory').select('user_id,display_name,support_level').inFilter('user_id',ids);final names={for(final p in people)p['user_id'].toString():p};if(!mounted)return;showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[Padding(padding:const EdgeInsets.all(16),child:Text(tr('أكثر الداعمين للروم','Top room supporters'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))),...sorted.take(20).map((e)=>ListTile(leading:const Icon(Icons.diamond,color:_gold),title:Text((names[e.key]?['display_name']??e.key.substring(0,8)).toString()),subtitle:Text('Support Lv. ${names[e.key]?['support_level']??1}'),trailing:Text('${e.value} 💎')))])));}catch(e){notice(e.toString());}
  }
  Future<void> showRoomLog()async{
    try{final rows=await Supabase.instance.client.from('room_activity_log').select('event_type,details,created_at,user_id').eq('room_id',widget.room['id']).order('created_at',ascending:false).limit(80);if(!mounted)return;showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[Padding(padding:const EdgeInsets.all(16),child:Text(tr('سجل نشاط الروم','Room activity log'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))),...rows.map((e)=>ListTile(leading:const Icon(Icons.history,color:_gold),title:Text(e['event_type'].toString()),subtitle:Text(e['details']?.toString()??''),trailing:Text(e['created_at'].toString().substring(0,16),style:const TextStyle(fontSize:9))))])));}catch(e){notice(e.toString());}
  }
  Future<void> createRoomChallenge()async{
    final title=TextEditingController(),description=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تحدي جديد','New challenge')),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:InputDecoration(labelText:tr('عنوان التحدي','Challenge title'))),TextField(controller:description,decoration:InputDecoration(labelText:tr('الوصف','Description')))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('إنشاء','Create')))]));if(ok==true&&title.text.trim().length>=2){try{await Supabase.instance.client.from('room_challenges').insert({'room_id':widget.room['id'],'title':title.text.trim(),'description':description.text.trim(),'created_by':uid});notice(tr('تم إنشاء التحدي.','Challenge created.'));}catch(e){notice(e.toString());}}title.dispose();description.dispose();
  }
  Future<void> sendRoomText()async{if(chatInput.text.trim().isEmpty||sendingChat)return;final value=chatInput.text;chatInput.clear();setState(()=>sendingChat=true);try{await data.sendRoomMessage(widget.room['id'],value);}catch(e){notice(e.toString());}finally{if(mounted)setState(()=>sendingChat=false);}}
  Future<void> _micStateQueue = Future<void>.value();
  bool _pttPressed = false;
  void pushToTalk(bool enabled) {
    if (!hasSeat || !audioReady || _pttPressed == enabled) return;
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
    final profile = Map<String, dynamic>.from(
      member['profile'] as Map? ?? const {},
    );
    final name = profile['display_name']?.toString() ??
        tr('عضو Alfredo', 'Alfredo member');
    final avatar = profile['avatar_url']?.toString();
    final userCode = profile['user_code']?.toString() ?? '—';
    final role = member['member_role']?.toString() ?? 'member';
    final supportLevel = profile['support_level'] ?? 1;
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
              Container(
                width: 42, height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 18),
              CircleAvatar(
                radius: 42,
                backgroundColor: _purple.withOpacity(.25),
                backgroundImage: avatar != null && avatar.isNotEmpty
                    ? NetworkImage(avatar) : null,
                child: avatar == null || avatar.isEmpty
                    ? const Icon(Icons.person, color: _gold, size: 38)
                    : null,
              ),
              const SizedBox(height: 10),
              Text(name, style: const TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold,
              )),
              const SizedBox(height: 5),
              Text('ID: $userCode',
                style: const TextStyle(color: _gold, fontSize: 12)),
              const SizedBox(height: 18),
              _memberInfoRow(Icons.mic, tr('مقعد المايك', 'Microphone seat'),
                  seatNumber.toString()),
              _memberInfoRow(Icons.workspace_premium,
                  tr('مستوى الدعم', 'Support level'), supportLevel.toString()),
              _memberInfoRow(Icons.shield_outlined,
                  tr('الصفة داخل الروم', 'Room role'), role),
              _memberInfoRow(
                member['is_muted'] == true ? Icons.mic_off : Icons.mic,
                tr('حالة المايك', 'Microphone status'),
                member['is_muted'] == true
                    ? tr('مكتوم', 'Muted') : tr('مفتوح', 'Live'),
              ),
              if ((profile['country_iso'] ?? '').toString().isNotEmpty)
                _memberInfoRow(Icons.flag_outlined,
                    tr('الدولة', 'Country'),
                    profile['country_iso'].toString().toUpperCase()),
              if ((profile['bio'] ?? '').toString().trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(profile['bio'].toString(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: FilledButton.styleFrom(backgroundColor: _purple),
                  child: Text(tr('إغلاق', 'Close')),
                ),
              ),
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
  Future<void> connectAudio({bool enableMic=false}) async{if(mounted)setState(() {audioReady=false;micOn=false;});try{await VoiceAudioService.instance.connect(widget.room['id'],enableMicrophone:enableMic);if(mounted)setState(() {audioReady=true;audioError=null;micOn=enableMic;});}catch(e){if(mounted)setState(() {audioReady=false;audioError=e.toString();});}}
  Future<void> refreshRoom() async{try{final list=await data.fetchRooms();final found=list.firstWhere((r)=>r['id']==widget.room['id']);if(mounted)setState(()=>widget.room.addAll(found));}catch(_){}}
  String tr(String a,String b)=>widget.english?b:a;
  String get uid=>Supabase.instance.client.auth.currentUser!.id;
  bool get hasSeat=>(widget.room['members'] as List? ?? const []).any((m)=>m is Map && m['user_id']==uid && m['seat_number']!=null);
  bool get canManageMembers=>widget.isOwner||(widget.room['members'] as List? ?? const []).any((m)=>m is Map&&m['user_id']==uid&&(m['member_role']=='moderator'||m['member_role']=='assistant'));
  int get micCount=>widget.room['mic_count'] as int;
  Future<void> manageSettings() async{
    final name=TextEditingController(text:widget.room['name']?.toString()??'');
    final description=TextEditingController(text:widget.room['description']?.toString()??'');
    final welcome=TextEditingController(text:widget.room['welcome_message']?.toString()??'');
    final announcement=TextEditingController(text:widget.room['announcement']?.toString()??'');
    int count=micCount; String backgroundKey=widget.room['background_key']?.toString()??'aurora'; bool isPublic=widget.room['is_public']!=false; String status='open'; String effect=widget.room['entrance_effect']?.toString()??'none'; String frame=widget.room['mic_frame']?.toString()??'default';
    final saved=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(ctx).viewInsets.bottom+20),
      child:SizedBox(height:MediaQuery.of(ctx).size.height*.78,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(tr('إعدادات الغرفة','Room settings'),style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        TextField(controller:name,maxLength:50,decoration:InputDecoration(labelText:tr('اسم الغرفة','Room name'))),
        TextField(controller:description,maxLength:300,decoration:InputDecoration(labelText:tr('الوصف','Description'))),
        TextField(controller:welcome,maxLength:180,decoration:InputDecoration(labelText:tr('رسالة الترحيب','Welcome message'))),
        TextField(controller:announcement,maxLength:180,decoration:InputDecoration(labelText:tr('الإعلان المثبت','Pinned announcement'))),
        ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.lock,color:_gold),title:Text(tr('رمز قفل الروم','Room access code')),subtitle:Text(widget.room['is_locked']==true?tr('القفل مفعل','Lock enabled'):tr('الروم مفتوح','Room is open')),onTap:()async{final code=TextEditingController();final ok=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تعيين رمز للروم','Set room code')),content:TextField(controller:code,obscureText:true,maxLength:12,decoration:InputDecoration(labelText:tr('4 إلى 12 خانة','4 to 12 characters'))),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(d,true),child:Text(tr('حفظ الرمز','Save code')))]));if(ok==true){try{await data.setRoomAccessCode(widget.room['id'],code.text);await refreshRoom();notice(tr('تم تفعيل قفل الروم.','Room lock enabled.'));}catch(e){notice(e.toString());}}code.dispose();}),
        if(widget.room['is_locked']==true)TextButton.icon(onPressed:()async{try{await data.clearRoomAccessCode(widget.room['id']);await refreshRoom();notice(tr('تم إلغاء قفل الروم.','Room unlocked.'));}catch(e){notice(e.toString());}},icon:const Icon(Icons.lock_open),label:Text(tr('إلغاء القفل','Remove lock'))),
        ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.image,color:_gold),title:Text(tr('صورة الروم المستقلة','Separate room image')),subtitle:Text(tr('اختر صورة من جهازك','Choose from your device')),onTap:()async{final image=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);if(image!=null){try{await data.updateRoomCover(widget.room['id'],image.path);await refreshRoom();notice(tr('تم تحديث صورة الروم.','Room image updated.'));}catch(e){notice(e.toString());}}}),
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

        FilledButton.icon(onPressed:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:const Color(0xFFB65CFF),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:15)),icon:const Icon(Icons.save_rounded),label:Text(tr('حفظ التغييرات','Save changes'),style:const TextStyle(fontWeight:FontWeight.bold)))
      ]))),
    )));
    if(saved==true){try{await data.updateRoomDetails(widget.room['id'],name:name.text,description:description.text,micCount:count,isPublic:isPublic,status:status,backgroundKey:backgroundKey=='default'?'aurora':backgroundKey);await Supabase.instance.client.from('rooms').update({'welcome_message':welcome.text.trim(),'announcement':announcement.text.trim(),'entrance_effect':effect,'mic_frame':frame}).eq('id',widget.room['id']).eq('owner_id',uid);await refreshRoom();if(mounted)setState((){});}catch(e){notice(e.toString());}}
    name.dispose();description.dispose();welcome.dispose();announcement.dispose();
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
          if(action=='remove'){await Supabase.instance.client.rpc('remove_room_member',params:{'p_room_id':widget.room['id'],'p_user_id':memberId});}
          else if(action=='speaker'){final used=members.map((x)=>x['seat_number']).whereType<int>().toSet();int? free;for(var i=1;i<=micCount;i++){if(!used.contains(i)){free=i;break;}}if(free==null){notice(tr('كل مقاعد المايك مشغولة.','All microphone seats are occupied.'));return;}await data.updateRoomMember(widget.room['id'],memberId,role:'speaker',seatNumber:free);}
          else if(action=='moderator'){await data.updateRoomMember(widget.room['id'],memberId,role:'moderator');}
          else if(action=='assistant'){await data.updateRoomMember(widget.room['id'],memberId,role:'assistant');}
          else if(action=='listener'){await data.updateRoomMember(widget.room['id'],memberId,role:'listener');}
          else if(action=='mute'){await Supabase.instance.client.rpc('set_room_member_controls',params:{'p_room_id':widget.room['id'],'p_user_id':memberId,'p_can_chat':m['can_chat']!=false,'p_is_muted':true,'p_banned':false});}
          else if(action=='unmute'){await Supabase.instance.client.rpc('set_room_member_controls',params:{'p_room_id':widget.room['id'],'p_user_id':memberId,'p_can_chat':m['can_chat']!=false,'p_is_muted':false,'p_banned':false});}
          else if(action=='block_chat'){await Supabase.instance.client.rpc('set_room_member_controls',params:{'p_room_id':widget.room['id'],'p_user_id':memberId,'p_can_chat':false,'p_is_muted':m['is_muted']==true,'p_banned':false});}
          else if(action=='allow_chat'){await Supabase.instance.client.rpc('set_room_member_controls',params:{'p_room_id':widget.room['id'],'p_user_id':memberId,'p_can_chat':true,'p_is_muted':m['is_muted']==true,'p_banned':false});}
          else if(action=='ban'){await Supabase.instance.client.rpc('set_room_member_controls',params:{'p_room_id':widget.room['id'],'p_user_id':memberId,'p_can_chat':false,'p_is_muted':true,'p_banned':true});}
          await refreshRoom();if(mounted){Navigator.pop(ctx);manageMembers();}
        }catch(e){notice(e.toString());}
      },itemBuilder:(_)=>[if(widget.isOwner)PopupMenuItem(value:'speaker',child:Text(tr('منح المايك','Make speaker'))),if(widget.isOwner)PopupMenuItem(value:'moderator',child:Text(tr('تعيين مشرف','Make moderator'))),if(widget.isOwner)PopupMenuItem(value:'assistant',child:Text(tr('تعيين مساعد','Make assistant'))),if(widget.isOwner)PopupMenuItem(value:'listener',child:Text(tr('إزالة صلاحية المايك','Remove speaker role'))),PopupMenuItem(value:'mute',child:Text(tr('كتم العضو','Mute member'))),PopupMenuItem(value:'unmute',child:Text(tr('إلغاء كتم العضو','Unmute member'))),PopupMenuItem(value:'block_chat',child:Text(tr('منع الكتابة','Block chat'))),PopupMenuItem(value:'allow_chat',child:Text(tr('السماح بالكتابة','Allow chat'))),PopupMenuItem(value:'ban',child:Text(tr('حظر من الروم','Ban from room'))),PopupMenuItem(value:'remove',child:Text(tr('إزالة من الغرفة','Remove member')))]));}),
      const SizedBox(height:8),TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close')))
    ]))));
  }
  Future<void> takeSeat(int n) async{
    if(busy)return;setState(()=>busy=true);
    try{await Supabase.instance.client.rpc('take_room_seat',params:{'p_room_id':widget.room['id'],'p_seat_number':n});await refreshRoom();await connectAudio(enableMic:true);await data.setRoomMicMuted(widget.room['id'],false);if(audioError==null)notice(tr('تم حجز المقعد وتشغيل المايك.','Seat reserved and microphone enabled.'));}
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
  Future<void> toggleMic() async{if(micOn){try{await VoiceAudioService.instance.setMicrophoneEnabled(false);await data.setRoomMicMuted(widget.room['id'],true);if(mounted)setState(()=>micOn=false);}catch(e){notice(e.toString());}}else{await connectAudio(enableMic:true);if(audioError!=null)notice(audioError!);else{await data.setRoomMicMuted(widget.room['id'],false);}}}
  Future<void> leave() async{try{await VoiceAudioService.instance.disconnect();await data.leaveRoom(widget.room['id']);}catch(_){}if(mounted)Navigator.pop(context);}
  void notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  @override
  Widget build(BuildContext context) {
    final count = micCount;
    final members = List<Map<String, dynamic>>.from(
      widget.room['members'] as List? ?? const [],
    );
    final seats = <int, Map<String, dynamic>>{};
    for (final member in members) {
      final seatNumber = member['seat_number'];
      if (seatNumber is int) seats[seatNumber] = member;
    }
    final roomId = widget.room['id'].toString();
    final coverUrl = widget.room['cover_url']?.toString();
    final backgroundUrl = (coverUrl != null && coverUrl.isNotEmpty)
        ? coverUrl
        : (_roomBackgrounds[widget.room['background_key']?.toString()] ??
            _roomBackgrounds['aurora']!);

    return Directionality(
      textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.room['name'] ?? '',
                  style: const TextStyle(fontSize: 16)),
              Text(
                'ID: ${widget.room['owner']?['user_code'] ?? widget.room['owner_id'].toString().substring(0, 8)} • ${members.length} ${tr('عضو', 'members')} • $followerCount ${tr('متابع', 'followers')}',
                style: const TextStyle(fontSize: 10, color: _muted),
              ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: toggleFollow,
              icon: Icon(
                following ? Icons.favorite : Icons.favorite_border,
                color: _gold,
              ),
            ),
            IconButton(onPressed: refreshRoom, icon: const Icon(Icons.refresh)),
            if (canManageMembers)
              IconButton(
                onPressed: manageMembers,
                icon: const Icon(Icons.people_alt),
              ),
            if (widget.isOwner)
              IconButton(
                onPressed: manageSettings,
                icon: const Icon(Icons.settings),
              ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Image.network(
                backgroundUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(color: _bg),
              ),
            ),
            Positioned.fill(
              child: Container(color: Colors.black.withOpacity(.56)),
            ),
            Column(
              children: [
                if (audioError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr('الصوت غير متصل: ', 'Audio not connected: ') +
                                audioError!,
                            style: const TextStyle(
                              color: Colors.orangeAccent,
                              fontSize: 10,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => connectAudio(),
                          child: Text(tr('إعادة الاتصال', 'Retry')),
                        ),
                      ],
                    ),
                  ),
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: Colors.black.withOpacity(.22),
                    border: Border.all(color: Colors.white.withOpacity(.12)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.room['description'] ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              tr('المايكات: ', 'Mics: ') +
                                  count.toString() +
                                  ' • ' +
                                  tr('المتابعون: ', 'Followers: ') +
                                  followerCount.toString(),
                              style: const TextStyle(
                                color: _gold,
                                fontSize: 11,
                              ),
                            ),
                            if ((widget.room['welcome_message'] ?? '')
                                .toString()
                                .isNotEmpty)
                              Text(
                                '❤️ ${widget.room['welcome_message']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if ((widget.room['announcement'] ?? '')
                                .toString()
                                .isNotEmpty)
                              Text(
                                '📌 ${widget.room['announcement']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      if (widget.room['is_locked'] == true)
                        const Icon(Icons.lock, color: _gold),
                    ],
                  ),
                ),
                if ((widget.room['welcome_message'] ?? '').toString().trim().isNotEmpty) Padding(padding:const EdgeInsets.fromLTRB(16,10,16,4),child:Container(width:double.infinity,padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF120B1C).withOpacity(.88),borderRadius:BorderRadius.circular(14),border:Border.all(color:_gold.withOpacity(.45))),child:Row(children:[const Icon(Icons.waving_hand_rounded,color:_gold),const SizedBox(width:9),Expanded(child:Text(widget.room['welcome_message'].toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w600)))]))),
                SizedBox(
                  height: (((count + 4) ~/ 5) * 82.0).clamp(150.0, 360.0).toDouble(),
                  child: GridView.builder(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    itemCount: count,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 4,
                      childAspectRatio: 1.12,
                    ),
                    itemBuilder: (context, index) {
                      final seatNumber = index + 1;
                      final member = seats[seatNumber];
                      final profile =
                          member?['profile'] as Map<String, dynamic>?;
                      final name = profile?['display_name']?.toString() ??
                          tr('فارغ', 'Empty');
                      final muted = member?['is_muted'] == true;
                      return InkWell(
                        onTap: member == null
                            ? () => takeSeat(seatNumber)
                            : () => showMemberInfo(member, seatNumber),
                        borderRadius: BorderRadius.circular(14),
                        child: Column(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: member == null
                                    ? _panel
                                    : _purple.withOpacity(.25),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: member == null ? _purple : _gold,
                                  width: 1.4,
                                ),
                              ),
                              child: member != null &&
                                      (profile?['avatar_url'] ?? '').toString().isNotEmpty
                                  ? ClipOval(child: Image.network(
                                      profile!['avatar_url'].toString(),
                                      width: 46, height: 46, fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.person, color: Colors.white,
                                      ),
                                    ))
                                  : Icon(
                                      member == null ? Icons.add : Icons.person,
                                      color: member == null ? _gold : Colors.white,
                                      size: 21,
                                    ),
                            ),
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 9,
                              ),
                            ),
                            if (member != null)
                              Text(
                                'Lv.${profile?['support_level'] ?? 1}',
                                style: const TextStyle(
                                  color: _gold,
                                  fontSize: 8,
                                ),
                              ),
                            if (member != null)
                              Icon(
                                muted ? Icons.mic_off : Icons.mic,
                                size: 11,
                                color: muted
                                    ? Colors.redAccent
                                    : Colors.greenAccent,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _panel.withOpacity(.92),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: StreamBuilder<List<Map<String, dynamic>>>(
                      stream: data.roomMessagesStream(roomId),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Text(
                              snapshot.error.toString(),
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final messages = snapshot.data!;
                        if (messages.isEmpty) {
                          return Center(
                            child: Text(
                              tr('ابدأوا الحديث في الروم',
                                  'Start chatting in the room'),
                              style: const TextStyle(color: _muted),
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final message = messages[index];
                            final isMine = message['sender_id'] == uid;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Align(
                                alignment: isMine
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isMine
                                        ? _purple.withOpacity(.24)
                                        : _bg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        isMine
                                            ? tr('أنت', 'You')
                                            : message['sender_id']
                                                .toString()
                                                .substring(0, 6),
                                        style: const TextStyle(
                                          color: _gold,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        message['body'].toString(),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: chatInput,
                          minLines: 1,
                          maxLines: 2,
                          enabled: following || widget.isOwner,
                          decoration: InputDecoration(
                            hintText: following || widget.isOwner
                                ? tr('اكتب رسالة للمتابعين...',
                                    'Message followers...')
                                : tr('تابع الروم لتتمكن من الكتابة',
                                    'Follow the room to chat'),
                            filled: true,
                            fillColor: _panel,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (_) => sendRoomText(),
                        ),
                      ),
                      IconButton.filled(
                        onPressed: (following || widget.isOwner) && !sendingChat
                            ? sendRoomText
                            : null,
                        icon: const Icon(Icons.send),
                        style: IconButton.styleFrom(backgroundColor: _purple),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                    child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _bottomControl(
                          Icons.card_giftcard,
                          tr('الهدايا', 'Gifts'),
                          sendGift,
                        ),
                        _bottomControl(
                          Icons.auto_awesome,
                          tr('المؤثرات', 'Effects'),
                          () => showModalBottomSheet(
                            context: context,
                            backgroundColor: _panel,
                            builder: (context) => SafeArea(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ListTile(
                                    title: Text(tr('مؤثرات الدخول',
                                        'Entrance effects')),
                                    onTap: () => Navigator.pop(context),
                                  ),
                                  ListTile(
                                    title: Text(
                                        tr('إطارات المايك', 'Mic frames')),
                                    onTap: () => Navigator.pop(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _bottomControl(
                          micOn ? Icons.mic : Icons.mic_off,
                          micOn ? tr('كتم', 'Mute') : tr('فتح', 'Unmute'),
                          audioReady && hasSeat ? toggleMic : null,
                        ),
                        if (hasSeat && !micOn)
                          SizedBox(
                            width: 112,
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (_) => pushToTalk(true),
                              onPointerUp: (_) => pushToTalk(false),
                              onPointerCancel: (_) => pushToTalk(false),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: _pttPressed
                                      ? const Color(0xFF245B49)
                                      : _purple.withOpacity(.30),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: _pttPressed
                                        ? Colors.greenAccent : _gold,
                                    width: 1.3,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _pttPressed ? Icons.mic : Icons.touch_app,
                                      color: _pttPressed
                                          ? Colors.greenAccent : _gold,
                                      size: 21,
                                    ),
                                    Text(
                                      _pttPressed
                                          ? tr('تتكلم الآن', 'Speaking')
                                          : tr('اضغط باستمرار', 'Hold to talk'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 9, fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        _bottomControl(
                          Icons.tune,
                          tr('الإعدادات', 'Settings'),
                          widget.isOwner ? manageSettings : null,
                        ),
                        _bottomControl(
                          Icons.more_horiz,
                          tr('المزيد', 'More'),
                          showMoreRoomTools,
                        ),
                        IconButton.filledTonal(
                          onPressed: leave,
                          icon: const Icon(Icons.call_end,
                              color: Colors.redAccent),
                        ),
                      ],
                    ),
                  ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  Widget _bottomControl(IconData icon,String label,VoidCallback? action) {
    return SizedBox(
      width: 62,
      child: InkWell(
        onTap: action,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: action == null ? _muted : _gold, size: 20),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(fontSize: 9), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

}
