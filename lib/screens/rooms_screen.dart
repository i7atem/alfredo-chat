import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:country_picker/country_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:livekit_client/livekit_client.dart';
import '../widgets/voice_room_layout.dart';
import '../widgets/room_games_panel.dart';
import '../services/app_data_service.dart';
import '../services/app_theme.dart';
import '../services/voice_audio_service.dart';
import '../widgets/royal_avatar_frame.dart';

const _panel = AlfredoTokens.surfaceElevated, _purple = AlfredoTokens.primary, _gold = AlfredoTokens.gold, _muted = AlfredoTokens.textSecondary;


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
  'room_animated_aurora': 'https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=900&q=85',
  'room_animated_galaxy': 'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?w=900&q=85',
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
  String selectedCategory = 'all';
  String roomQuery = '';
  bool sortByActivity = true;
  int _loadGeneration = 0;
  final Set<String> _enteringRoomIds = <String>{};
  final TextEditingController _roomSearchController = TextEditingController();
  String? error;
  String tr(String a,String b)=>widget.english?b:a;
  String get uid=>Supabase.instance.client.auth.currentUser!.id;
  Map<String,dynamic>? get mine { for(final r in rooms){if(r['owner_id']==uid)return r;} return null; }
  @override void initState(){super.initState();load();}
  @override void dispose(){_roomSearchController.dispose();super.dispose();}
  Future<void> load() async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    setState(() { loading = true; error = null; });
    try {
      final result = await data.fetchRooms();
      List<Map<String,dynamic>> banners = [];
      try { banners = await data.fetchCommunityBanners(); } catch (_) {}
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        rooms = result;
        officialBanners = banners.where((b) => b['banner_type'] == 'official' && b['status'] == 'published').toList();
      });
    } catch (e) {
      if (mounted && generation == _loadGeneration) setState(() => error = tr('تعذر تحميل الغرف. تحقق من الاتصال وحاول مجدداً.','Could not load rooms. Check your connection and try again.'));
      debugPrint('Rooms load failed: $e');
    } finally {
      if (mounted && generation == _loadGeneration) setState(() => loading = false);
    }
  }
  void notice(String s,{bool isError=false}){if(mounted){final errorColor=Theme.of(context).colorScheme.error;ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor:isError?errorColor:null,content:Text(s)));}}
  Future<void> createRoom() async {
    if(mine!=null){notice(tr('لديك غرفة واحدة بالفعل.','You already have one room.'));return;}
    final n=TextEditingController(), d=TextEditingController(); int m=18; String category='chat';
    final ok=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,backgroundColor:_panel,builder:(c)=>StatefulBuilder(builder:(c,ss)=>Padding(
      padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(c).viewInsets.bottom+24),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(tr('إنشاء غرفة صوتية','Create voice room'),style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
        const SizedBox(height:14),TextField(controller:n,maxLength:50,onChanged:(_)=>ss((){}),decoration:InputDecoration(labelText:tr('اسم الغرفة','Room name'))),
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
        FilledButton(onPressed:n.text.trim().length>=2?()=>Navigator.pop(c,true):null,child:Text(tr('إنشاء','Create')))
      ]))));
    if(ok==true){try{await data.createRoom(name:n.text,description:d.text,micCount:m,category:category);await load();}catch(e){notice(e.toString(),isError:true);}}
    n.dispose();d.dispose();
  }
  Future<void> deleteRoom(Map<String,dynamic> r) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(backgroundColor:_panel,title:Text(tr('حذف الغرفة؟','Delete room?')),content:Text(tr('سيتم حذف الغرفة نهائياً.','This room will be deleted.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(c,true),style:FilledButton.styleFrom(backgroundColor:Theme.of(c).colorScheme.error,foregroundColor:Theme.of(c).colorScheme.onError),child:Text(tr('حذف','Delete')))]));
    if(ok==true){try{await data.deleteRoom(r['id']);await load();}catch(e){notice(e.toString(),isError:true);}}
  }
  Future<void> enter(Map<String,dynamic> r) async {
    final roomId = r['id']?.toString();
    if (roomId == null || roomId.isEmpty || !_enteringRoomIds.add(roomId)) return;
    if (mounted) setState(() {});
    String? code;
    try {
      if (r['is_locked'] == true && r['owner_id'] != uid) {
        final controller = TextEditingController();
        final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          backgroundColor: _panel,
          title: Text(tr('الغرفة مقفلة 🔒','Locked room 🔒')),
          content: TextField(controller: controller, obscureText: true, keyboardType: TextInputType.visiblePassword,
            decoration: InputDecoration(labelText: tr('أدخل رمز الغرفة','Enter room code'))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx,false), child: Text(tr('إلغاء','Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx,true), child: Text(tr('دخول','Join'))),
          ],
        ));
        if (accepted != true) { controller.dispose(); return; }
        code = controller.text.trim();
        controller.dispose();
        if (code.isEmpty) { notice(tr('أدخل رمز الغرفة أولاً.','Enter the room code first.'),isError:true); return; }
      }
      await data.joinRoom(roomId, accessCode: code);
      try { await data.recordRoomVisit(roomId); } catch (historyError) { debugPrint('Recent room history write failed: $historyError'); }
      final fresh = await data.fetchRooms();
      Map<String,dynamic>? updated;
      for (final item in fresh) { if (item['id']?.toString() == roomId) { updated = item; break; } }
      if (updated == null) {
        notice(tr('تم تحديث حالة الغرفة. حدّث القائمة وحاول مجدداً.','The room changed. Refresh and try again.'),isError:true);
        await load();
        return;
      }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => VoiceRoomScreen(
        room: updated!, english: widget.english, isOwner: r['owner_id'] == uid,
      )));
      if (mounted) await load();
    } catch (e) {
      final message = e.toString();
      if (message.contains('ROOM_CODE_REQUIRED') || message.contains('ROOM_CODE_INVALID')) {
        notice(tr('رمز الغرفة غير صحيح.','The room code is incorrect.'),isError:true);
      } else if (message.contains('ROOM_FULL') || message.contains('ROOM_CAPACITY')) {
        notice(tr('الغرفة ممتلئة حالياً.','This room is currently full.'),isError:true);
      } else if (message.contains('ROOM_NOT_OPEN') || message.contains('ROOM_NOT_FOUND')) {
        notice(tr('هذه الغرفة لم تعد متاحة. حدّث القائمة.','This room is no longer available. Refresh the list.'),isError:true);
        if (mounted) await load();
      } else {
        notice(tr('تعذر الدخول إلى الغرفة. تحقق من الاتصال وحاول مجدداً.','Could not join the room. Check your connection and try again.'),isError:true);
        debugPrint('Enter room failed: $e');
      }
    } finally {
      _enteringRoomIds.remove(roomId);
      if (mounted) setState(() {});
    }
  }
  @override Widget build(BuildContext context) {
    final my = mine;
    final countryCodes = rooms.map((r) => (r['owner'] as Map<String,dynamic>?)?['country_iso']?.toString().toUpperCase() ?? '')
      .where((v) => v.length == 2).toSet().toList()..sort();
    final q = roomQuery.trim().toLowerCase();
    final visibleRooms = rooms.where((r) {
      if (r['owner_id'] == uid) return false;
      final owner = r['owner'] as Map<String,dynamic>?;
      final country = (owner?['country_iso'] ?? '').toString().toUpperCase();
      final category = (r['category'] ?? 'chat').toString();
      final name = (r['name'] ?? '').toString().toLowerCase();
      final description = (r['description'] ?? '').toString().toLowerCase();
      final id = (r['id'] ?? '').toString().toLowerCase();
      return (selectedCountry == 'ALL' || country == selectedCountry) &&
        (selectedCategory == 'all' || category == selectedCategory) &&
        (q.isEmpty || name.contains(q) || description.contains(q) || id.contains(q) || (r['room_code']??'').toString().toLowerCase().contains(q) ||
          (owner?['display_name'] ?? '').toString().toLowerCase().contains(q));
    }).toList();
    if (sortByActivity) {
      visibleRooms.sort((a,b) => ((b['member_count'] as num?)?.toInt() ?? (b['members'] as List? ?? const []).length)
        .compareTo((a['member_count'] as num?)?.toInt() ?? (a['members'] as List? ?? const []).length));
    }
    final theme = Theme.of(context);
    return Directionality(
      textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF090316),
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: const Color(0xFF170A2E),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('الغرف الصوتية','Voice rooms'),style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(tr('${rooms.length} غرفة متاحة','${rooms.length} rooms available'),style: TextStyle(fontSize: 10,color: theme.colorScheme.onSurface.withOpacity(.55))),
          ]),
          actions: [
            IconButton(tooltip: tr('الإشعارات','Notifications'),onPressed: widget.onNotifications,icon: const Icon(Icons.notifications_none_rounded)),
            IconButton(tooltip: tr('البحث العام','Global search'),onPressed: widget.onSearch ?? _searchRooms,icon: const Icon(Icons.search_rounded)),
            IconButton(tooltip: tr('تحديث','Refresh'),onPressed: loading ? null : load,icon: const Icon(Icons.refresh_rounded)),
            const SizedBox(width: 4),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: loading ? null : createRoom,
          backgroundColor: const Color(0xFFF59E0B),
          foregroundColor: const Color(0xFF32105F),
          elevation: 10,
          icon: const Icon(Icons.add_rounded), label: Text(tr('إنشاء غرفة','Create room'),style:const TextStyle(fontWeight:FontWeight.w900)),
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF2E1065), Color(0xFF130629), Color(0xFF090316)],
            ),
          ),
          child: loading && rooms.isEmpty
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD978)))
          : error != null && rooms.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(28),child: Column(mainAxisSize: MainAxisSize.min,children: [
                Icon(Icons.cloud_off_rounded,size:48,color:theme.colorScheme.error),
                const SizedBox(height:12),Text(error!,textAlign:TextAlign.center),
                const SizedBox(height:12),FilledButton.icon(onPressed:load,icon:const Icon(Icons.refresh),label:Text(tr('إعادة المحاولة','Try again'))),
              ])))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16,8,16,100),
                  children: [
                    if (officialBanners.isNotEmpty) ...[
                      SizedBox(height: 154,child: PageView.builder(
                        itemCount: officialBanners.length,
                        itemBuilder: (context,index) {
                          final banner = officialBanners[index];
                          return Padding(padding: const EdgeInsets.symmetric(horizontal:3,vertical:2),child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Stack(fit:StackFit.expand,children:[
                              Image.network(banner['image_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:Color(0xFF30234F))),
                              const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.transparent,Color(0xDD0D0A1A)]))),
                              Positioned(right:14,left:14,bottom:12,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                                Text(banner['title'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w900)),
                                if ((banner['caption'] ?? '').toString().isNotEmpty) Text(banner['caption'].toString(),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:10)),
                              ])),
                              Positioned(top:10,right:10,child:Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),decoration:BoxDecoration(color:const Color(0xE6220F45),borderRadius:BorderRadius.circular(20)),child:Text(tr('إعلان رسمي','Official ad'),style:const TextStyle(color:Color(0xFFFFD36E),fontSize:9,fontWeight:FontWeight.bold)))),
                            ]),
                          ));
                        },
                      )),
                      const SizedBox(height:14),
                    ],
                    Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF5B21B6),Color(0xFF220F45),Color(0xFF090316)]),
                        border: Border.all(color:const Color(0xBFC084FC),width:1.3),
                        boxShadow:[BoxShadow(color:_purple.withOpacity(.30),blurRadius:28,offset:const Offset(0,8)),BoxShadow(color:_gold.withOpacity(.08),blurRadius:18)],
                      ),
                      child: Row(children:[
                        Container(width:46,height:46,decoration:BoxDecoration(color:_gold.withOpacity(.14),borderRadius:BorderRadius.circular(15)),child:const Icon(Icons.graphic_eq_rounded,color:_gold,size:27)),
                        const SizedBox(width:12),
                        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                          Text(tr('مساحتك الصوتية تبدأ هنا','Your voice space starts here'),style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w900)),
                          const SizedBox(height:4),
                          Text(tr('غرف دردشة وموسيقى وألعاب، من 1 إلى 30 مقعد مايك.','Chat, music and game rooms with 1 to 30 mic seats.'),style:const TextStyle(color:Colors.white70,fontSize:10,height:1.4)),
                        ])),
                      ]),
                    ),
                    if (my != null) ...[
                      const SizedBox(height:20),
                      Row(children:[Expanded(child:Text(tr('غرفتي','My room'),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900))),const Icon(Icons.stars_rounded,color:_gold,size:18)]),
                      const SizedBox(height:9),
                      roomTile(my,true,()=>enter(my),()=>deleteRoom(my)),
                    ],
                    const SizedBox(height:17),
                    Text(tr('اكتشف الغرف','Discover rooms'),style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
                    const SizedBox(height:10),
                    TextField(
                      controller:_roomSearchController,
                      onChanged:(value)=>setState(()=>roomQuery=value),
                      decoration:InputDecoration(
                        hintText:tr('ابحث باسم الغرفة أو الوصف أو المعرّف','Search by room name, description or ID'),
                        prefixIcon:const Icon(Icons.search_rounded,color:Color(0xFFFFD978)),
                        suffixIcon:roomQuery.isEmpty?null:IconButton(onPressed:(){_roomSearchController.clear();setState(()=>roomQuery='');},icon:const Icon(Icons.close_rounded)),
                        filled:true,fillColor:const Color(0xD9220F45),
                        contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:13),
                        border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0x73C084FC),width:1.2)),
                        enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0x73C084FC),width:1.2)),
                        focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0xFFFFD978),width:1.5)),
                      ),
                    ),
                    const SizedBox(height:14),
                    Text(tr('التصنيفات','Categories'),style:const TextStyle(fontSize:13,fontWeight:FontWeight.w800)),
                    const SizedBox(height:8),
                    SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,children:[
                      _roomFilterChip(tr('الكل','All'),selectedCategory=='all',()=>setState(()=>selectedCategory='all'),Icons.apps_rounded),
                      _roomFilterChip(tr('دردشة','Chat'),selectedCategory=='chat',()=>setState(()=>selectedCategory='chat'),Icons.forum_rounded),
                      _roomFilterChip(tr('موسيقى','Music'),selectedCategory=='music',()=>setState(()=>selectedCategory='music'),Icons.music_note_rounded),
                      _roomFilterChip(tr('ألعاب','Games'),selectedCategory=='games',()=>setState(()=>selectedCategory='games'),Icons.sports_esports_rounded),
                      _roomFilterChip(tr('تعارف','Social'),selectedCategory=='social',()=>setState(()=>selectedCategory='social'),Icons.diversity_3_rounded),
                    ])),
                    const SizedBox(height:14),
                    Row(children:[
                      Expanded(child:Text(tr('الدولة','Country'),style:const TextStyle(fontSize:13,fontWeight:FontWeight.w800))),
                      TextButton.icon(
                        onPressed:()=>setState(()=>sortByActivity=!sortByActivity),
                        icon:Icon(sortByActivity?Icons.trending_up_rounded:Icons.schedule_rounded,size:16),
                        label:Text(sortByActivity?tr('الأكثر نشاطاً','Most active'):tr('الأحدث','Newest')),
                      ),
                    ]),
                    SizedBox(height:40,child:ListView(scrollDirection:Axis.horizontal,children:[
                      Padding(padding:const EdgeInsetsDirectional.only(end:6),child:ChoiceChip(label:Text(tr('كل الدول','All countries')),selected:selectedCountry=='ALL',onSelected:(_)=>setState(()=>selectedCountry='ALL'))),
                      ...countryCodes.map((iso){
                        final country=CountryParser.parseCountryCode(iso);
                        return Padding(padding:const EdgeInsetsDirectional.only(end:6),child:ChoiceChip(
                          label:Text('${country.flagEmoji} ${country.name}'),selected:selectedCountry==iso,
                          onSelected:(_)=>setState(()=>selectedCountry=iso),
                        ));
                      }),
                    ])),
                    const SizedBox(height:14),
                    Row(children:[
                      Expanded(child:Text(tr('الغرف المتاحة','Available rooms'),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900))),
                      Text('${visibleRooms.length}',style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),
                    ]),
                    const SizedBox(height:10),
                    if (visibleRooms.isEmpty)
                      Container(
                        padding:const EdgeInsets.symmetric(vertical:30,horizontal:20),
                        decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xD9220F45),Color(0xE6170A2E)]),borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0x73C084FC),width:1.2),boxShadow:[BoxShadow(color:_purple.withOpacity(.20),blurRadius:20)]),
                        child:Column(children:[
                          const Icon(Icons.meeting_room_outlined,size:42,color:_gold),
                          const SizedBox(height:10),
                          Text(tr('ما لقينا غرف تطابق بحثك','No rooms match your filters'),style:const TextStyle(fontWeight:FontWeight.w800)),
                          const SizedBox(height:5),
                          Text(tr('غيّر التصنيف أو الدولة أو كلمات البحث.','Try another category, country or search term.'),textAlign:TextAlign.center,style:TextStyle(color:theme.colorScheme.onSurface.withOpacity(.55),fontSize:11)),
                          TextButton(onPressed:(){_roomSearchController.clear();setState(() { selectedCategory='all'; selectedCountry='ALL'; roomQuery=''; });},child:Text(tr('مسح الفلاتر','Clear filters'))),
                        ]),
                      )
                    else
                      ...visibleRooms.map((r)=>roomTile(r,false,()=>enter(r),null)),
                    if (error != null) Padding(padding:const EdgeInsets.only(top:10),child:Text(error!,style:TextStyle(color:theme.colorScheme.error,fontSize:11))),
                  ],
                ),
              ),
          ),
      ),
    );
  }

  Widget _roomFilterChip(String label,bool selected,VoidCallback onTap,IconData icon) {
    return Padding(
      padding:const EdgeInsetsDirectional.only(end:7),
      child:ChoiceChip(
        selected:selected,
        onSelected:(_)=>onTap(),
        avatar:Icon(icon,size:15,color:selected?_gold:Theme.of(context).colorScheme.onSurface.withOpacity(.7)),
        label:Text(label),
        selectedColor:_gold.withOpacity(.20),
        backgroundColor:const Color(0xD9220F45),
        side:BorderSide(color:selected?_gold.withOpacity(.85):const Color(0x73C084FC),width:selected?1.4:1),
        labelStyle:TextStyle(fontSize:11,fontWeight:FontWeight.w800,color:selected?_gold:Colors.white70),
      ),
    );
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
  Widget roomTile(Map<String,dynamic> r,bool own,VoidCallback tap,VoidCallback? del) {
    final owner = r['owner'] as Map<String,dynamic>?;
    final cover = r['cover_url']?.toString();
    final fallback = _roomBackgrounds[r['background_key']?.toString() ?? 'aurora'] ?? _roomBackgrounds['aurora']!;
    final members = r['members'] as List? ?? const [];
    final count = (r['member_count'] as num?)?.toInt() ?? members.length;
    final micCount = (r['mic_count'] as num?)?.toInt() ?? 8;
    final locked = r['is_locked'] == true;
    final isPrivate = r['is_public'] == false;
    final category = (r['category'] ?? 'chat').toString();
    final entering = _enteringRoomIds.contains(r['id']?.toString());
    final categoryLabel = switch(category) {
      'music' => tr('موسيقى','Music'),
      'games' => tr('ألعاب','Games'),
      'social' => tr('تعارف','Social'),
      _ => tr('دردشة','Chat'),
    };
    return Padding(
      padding:const EdgeInsets.only(bottom:13),
      child:Material(
        color:Colors.transparent,
        borderRadius:BorderRadius.circular(22),
        child:InkWell(
          onTap:entering?null:tap,
          borderRadius:BorderRadius.circular(22),
          child:ClipRRect(
            borderRadius:BorderRadius.circular(22),
            child:SizedBox(
              height:178,
              child:Stack(fit:StackFit.expand,children:[
                Image.network(
                  cover!=null&&cover.isNotEmpty?cover:fallback,
                  fit:BoxFit.cover,
                  errorBuilder:(_,__,___)=>const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(colors:[Color(0xFF38224F),Color(0xFF171329)]))),
                ),
                const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
                  begin:Alignment.topCenter,end:Alignment.bottomCenter,
                  colors:[Color(0x22000000),Color(0x330B0714),Color(0xF20A0712)],
                  stops:[0,.38,1],
                ))),
                Positioned(top:11,left:11,right:11,child:Row(children:[
                  _roomStatusPill(
                    locked?Icons.lock_rounded:Icons.graphic_eq_rounded,
                    locked?tr('خاصة برمز','Code protected'):isPrivate?tr('خاصة','Private'):tr('مفتوحة','Open'),
                    _gold,
                  ),
                  const SizedBox(width:6),
                  _roomStatusPill(Icons.category_rounded,categoryLabel,Colors.white),
                  if(r['is_support_room']==true) ...[
                    const SizedBox(width:6),
                    _roomStatusPill(Icons.support_agent_rounded,tr('دعم رسمي','Official support'),const Color(0xFF8BE9D2)),
                  ],
                  if((r['room_code']??'').toString().isNotEmpty) ...[const SizedBox(width:6),_roomStatusPill(Icons.tag_rounded,(r['room_code']??'').toString(),_gold)],
                  const Spacer(),
                  if(own)PopupMenuButton<String>(
                    onSelected:(v){if(v=='delete')del?.call();},
                    itemBuilder:(_)=>[
                      PopupMenuItem(value:'delete',child:Text(tr('حذف الغرفة','Delete room'),style:TextStyle(color:Theme.of(context).colorScheme.error))),
                    ],
                    icon:const Icon(Icons.more_vert_rounded,color:Colors.white),
                  ),
                ])),
                Positioned(left:14,right:14,bottom:13,child:Row(
                  crossAxisAlignment:CrossAxisAlignment.end,
                  children:[
                    Expanded(child:Column(
                      crossAxisAlignment:CrossAxisAlignment.start,
                      mainAxisSize:MainAxisSize.min,
                      children:[
                        Text(r['name']?.toString()??tr('غرفة صوتية','Voice room'),maxLines:1,overflow:TextOverflow.ellipsis,
                          style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w900,shadows:[Shadow(color:Colors.black54,blurRadius:8)])),
                        if((r['description']??'').toString().trim().isNotEmpty)
                          Padding(padding:const EdgeInsets.only(top:3),child:Text(r['description'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:10))),
                        const SizedBox(height:8),
                        Row(children:[
                          RoyalAvatarFrame(
                            size:22,
                            showCrown:false,
                            accent:_gold,
                            child:owner?['avatar_url']?.toString().isNotEmpty==true
                              ?Image.network(owner!['avatar_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:Color(0xFF5B21B6),child:Icon(Icons.person_rounded,size:12,color:Colors.white)))
                              :const ColoredBox(color:Color(0xFF5B21B6),child:Icon(Icons.person_rounded,size:12,color:Colors.white)),
                          ),
                          const SizedBox(width:5),
                          Flexible(child:Text((owner?['display_name']??tr('عضو','Member')).toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:9,fontWeight:FontWeight.w600))),
                          const SizedBox(width:11),
                          const Icon(Icons.people_alt_rounded,color:Color(0xFFFFD978),size:13),
                          const SizedBox(width:3),
                          Text(count.toString(),style:const TextStyle(color:Colors.white,fontSize:10,fontWeight:FontWeight.w700)),
                          const SizedBox(width:10),
                          const Icon(Icons.mic_rounded,color:_gold,size:13),
                          const SizedBox(width:3),
                          Text('$micCount',style:const TextStyle(color:Colors.white,fontSize:10,fontWeight:FontWeight.w700)),
                        ]),
                      ],
                    )),
                    const SizedBox(width:10),
                    if(!own)Container(
                      decoration:BoxDecoration(
                        borderRadius:BorderRadius.circular(15),
                        gradient:const LinearGradient(colors:[Color(0xFFFEF08A),Color(0xFFF59E0B),Color(0xFFD97706)]),
                        boxShadow:[BoxShadow(color:_gold.withOpacity(.30),blurRadius:18,offset:const Offset(0,4))],
                      ),
                      child:FilledButton.icon(
                        onPressed:entering?null:tap,
                        style:FilledButton.styleFrom(
                          backgroundColor:Colors.transparent,shadowColor:Colors.transparent,
                          foregroundColor:const Color(0xFF32105F),padding:const EdgeInsets.symmetric(horizontal:13,vertical:10),
                          minimumSize:const Size(0,38),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15)),
                        ),
                        icon:entering?const SizedBox(width:13,height:13,child:CircularProgressIndicator(strokeWidth:2,color:Color(0xFF32105F))):const Icon(Icons.login_rounded,size:15),
                        label:Text(entering?tr('جارٍ الدخول','Joining'):tr('دخول','Join'),style:const TextStyle(fontSize:11,fontWeight:FontWeight.w900)),
                      ),
                    ),
                  ],
                )),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xBFC084FC), width: 1.25),
                        boxShadow: [
                          BoxShadow(color: _purple.withOpacity(.24), blurRadius: 18, spreadRadius: .4),
                        ],
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roomStatusPill(IconData icon,String label,Color accent) {
    return Container(
      padding:const EdgeInsets.symmetric(horizontal:9,vertical:6),
      decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xE6220F45),Color(0xE6170A2E)]),borderRadius:BorderRadius.circular(30),border:Border.all(color:accent==_gold?_gold.withOpacity(.72):const Color(0x73C084FC),width:1.1),boxShadow:[BoxShadow(color:accent==_gold?_gold.withOpacity(.10):_purple.withOpacity(.16),blurRadius:12)]),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        Icon(icon,color:accent,size:12),const SizedBox(width:5),
        Text(label,style:TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w800)),
      ]),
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
  Set<String> ownedRoomBackgroundKeys=<String>{},ownedMicFrameKeys=<String>{},ownedEntranceEffectKeys=<String>{};
  Future<void> _loadOwnedRoomCosmetics() async {
    try {
      final db=Supabase.instance.client;
      final userId=db.auth.currentUser?.id;
      if(userId==null)return;
      final inventory=await db.from('user_inventory').select('item_id').eq('user_id',userId);
      final ids=List<Map<String,dynamic>>.from(inventory).map((row)=>row['item_id'].toString()).toList();
      if(ids.isEmpty)return;
      final items=await db.from('store_items').select('category,asset_key').inFilter('id',ids);
      final rows=List<Map<String,dynamic>>.from(items);
      if(mounted)setState((){
        ownedRoomBackgroundKeys=rows.where((row)=>row['category']=='room_background'||row['category']=='animated_room_background').map((row)=>row['asset_key'].toString()).toSet();
        ownedMicFrameKeys=rows.where((row)=>row['category']=='mic_frame'||row['category']=='mic_effect').map((row)=>row['asset_key'].toString()).toSet();
        ownedEntranceEffectKeys=rows.where((row)=>row['category']=='entrance_effect').map((row)=>row['asset_key'].toString()).toSet();
      });
    } catch(e){debugPrint('Room cosmetic inventory load: $e');}
  }
  Future<void> _loadRoomMemberCosmetics()async{
    try{
      final db=Supabase.instance.client;
      final members=List<Map<String,dynamic>>.from(widget.room['members'] as List? ?? const []);
      final ids=members.map((m)=>m['user_id']?.toString()??'').where((id)=>id.isNotEmpty).toList();
      if(ids.isEmpty)return;
      final loadout=await db.from('user_cosmetic_loadout').select('user_id,slot,item_id').inFilter('user_id',ids);
      final rows=List<Map<String,dynamic>>.from(loadout);
      final itemIds=rows.map((r)=>r['item_id'].toString()).toSet().toList();
      final itemMap=<String,Map<String,dynamic>>{};
      if(itemIds.isNotEmpty){
        final items=await db.from('store_items').select('id,category,asset_key,animation_key,rarity,item_code,name,name_en').inFilter('id',itemIds);
        for(final item in List<Map<String,dynamic>>.from(items)){itemMap[item['id'].toString()]=item;}
      }
      final byUser=<String,Map<String,dynamic>>{};
      for(final row in rows){
        final userId=row['user_id'].toString(),slot=row['slot'].toString(),itemId=row['item_id'].toString();
        final item=itemMap[itemId];if(item==null)continue;
        byUser.putIfAbsent(userId,()=>{})[slot]=item;
      }
      for(final member in members){
        final userId=member['user_id']?.toString()??'';
        final profile=Map<String,dynamic>.from(member['profile'] as Map? ?? const {});
        profile['cosmetics']=byUser[userId]??<String,dynamic>{};
        member['profile']=profile;
      }
      if(mounted)setState(()=>widget.room['members']=members);
    }catch(e){debugPrint('Room member cosmetics load: $e');}
  }
  bool busy=false, audioReady=false, micOn=false, following=false, sendingChat=false, favorite=false, _didLeave=false; int followerCount=0;
  final Map<String,String> _giftRequestKeys={};
  String? audioError; RealtimeChannel? roomChannel;
  Room? _observedLiveKitRoom;
  Set<String> activeSpeakerIds = <String>{};
  int roomPoints = 0; String? agencyRoomId; String agencyRoomRole='member';
  late final Stream<List<Map<String,dynamic>>> roomMessages;
  @override void initState(){super.initState();roomMessages=data.roomMessagesStream(widget.room['id'].toString());roomChannel=Supabase.instance.client.channel('room-members-'+widget.room['id'].toString()).onPostgresChanges(event:PostgresChangeEvent.all,schema:'public',table:'room_members',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'room_id',value:widget.room['id']),callback:(payload){refreshRoom();}).subscribe();connectAudio();refreshRoom();loadFollow();loadRoomPoints();_loadOwnedRoomCosmetics();_loadRoomMemberCosmetics();}
  @override void dispose(){if(!_didLeave)unawaited(data.leaveRoom(widget.room['id'].toString()));_detachLiveKitListener();chatInput.dispose();if(roomChannel!=null)Supabase.instance.client.removeChannel(roomChannel!);VoiceAudioService.instance.disconnect();super.dispose();}
  Future<void> loadFollow()async{try{final value=await data.isFollowingRoom(widget.room['id']);final count=await data.roomFollowerCount(widget.room['id']);final fav=await Supabase.instance.client.from('room_favorites').select('room_id').eq('room_id',widget.room['id']).eq('user_id',uid).maybeSingle();if(mounted)setState((){following=value;followerCount=count;favorite=fav!=null;});}catch(_){}}
  Future<void> toggleFollow()async{final next=!following;try{await data.followRoom(widget.room['id'],next);final count=await data.roomFollowerCount(widget.room['id']);if(mounted)setState((){following=next;followerCount=count;});notice(next?tr('أصبحت تتابع الروم.','You are following this room.'):tr('تم إلغاء متابعة الروم.','Room unfollowed.'));}catch(e){notice(e.toString(),isError:true);}}
  Future<void> shareRoomInvite()async{
    final roomId=widget.room['id']?.toString()??'';
    final roomName=widget.room['name']?.toString()??'Alfredo Chat';
    final roomCode=widget.room['room_code']?.toString()??roomId;
    await Clipboard.setData(ClipboardData(text:'انضم إلى غرفة $roomName في Alfredo Chat\\nRoom Code: $roomCode'));
    notice(tr('تم نسخ دعوة الغرفة.','Room invite copied.'));
  }
  Future<void> showMoreRoomTools()async{
    await showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
      ListTile(leading:Icon(favorite?Icons.favorite:Icons.favorite_border,color:_gold),title:Text(favorite?tr('إزالة من المفضلة','Remove favorite'):tr('إضافة للمفضلة','Add to favorites')),onTap:()async{Navigator.pop(ctx);try{await data.toggleRoomFavorite(widget.room['id'],!favorite);if(mounted)setState(()=>favorite=!favorite);}catch(e){notice(e.toString(),isError:true);}}),
      ListTile(leading:const Icon(Icons.leaderboard,color:_gold),title:Text(tr('أكثر الداعمين','Top supporters')),onTap:(){Navigator.pop(ctx);showTopSupporters();}),
      if(widget.isOwner||myStaffRole=='assistant'||myStaffRole=='agent')ListTile(leading:const Icon(Icons.history,color:_gold),title:Text(tr('سجل نشاط الروم','Room activity log')),onTap:(){Navigator.pop(ctx);showRoomLog();}),
      if(widget.isOwner)ListTile(leading:const Icon(Icons.emoji_events,color:_gold),title:Text(tr('إنشاء تحدٍ','Create challenge')),onTap:(){Navigator.pop(ctx);createRoomChallenge();}),
    ])));
  }
  Future<void> showTopSupporters()async{
    try{final rows=await Supabase.instance.client.from('gift_events').select('sender_id,total_coins').eq('room_id',widget.room['id']);final totals=<String,int>{};for(final row in rows){final id=row['sender_id'].toString();totals[id]=(totals[id]??0)+(row['total_coins'] as num).toInt();}final sorted=totals.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));final ids=sorted.take(20).map((e)=>e.key).toList();final people=ids.isEmpty?[]:await Supabase.instance.client.from('member_directory').select('user_id,display_name,support_level').inFilter('user_id',ids);final names={for(final p in people)p['user_id'].toString():p};if(!mounted)return;showModalBottomSheet(context:context,backgroundColor:_panel,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[Padding(padding:const EdgeInsets.all(16),child:Text(tr('أكثر الداعمين للروم','Top room supporters'),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))),...sorted.take(20).map((e)=>ListTile(leading:const Icon(Icons.diamond,color:_gold),title:Text((names[e.key]?['display_name']??e.key.substring(0,8)).toString()),subtitle:Text('Support Lv. ${names[e.key]?['support_level']??1}'),trailing:Text('${e.value} 💎')))])));}catch(e){notice(e.toString(),isError:true);}
  }
  Future<void> showRoomLog()async{
    try{
      final client=Supabase.instance.client;
      final activity=await client.from('room_activity_log')
        .select('event_type,details,created_at,user_id')
        .eq('room_id',widget.room['id'])
        .order('created_at',ascending:false)
        .limit(60);
      if(!mounted)return;
      showModalBottomSheet(
        context:context,
        backgroundColor:_panel,
        isScrollControlled:true,
        builder:(ctx)=>SafeArea(child:ListView(
          shrinkWrap:true,
          children:[
            Padding(
              padding:const EdgeInsets.all(16),
              child:Text(tr('سجل نشاط الروم','Room activity log'),
                style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
            ),
            if(activity.isEmpty)
              Padding(
                padding:const EdgeInsets.all(20),
                child:Text(tr('لا توجد أحداث مسجلة بعد.','No activity recorded yet.')),
              ),
            ...activity.map((e)=>ListTile(
              leading:const Icon(Icons.history,color:_gold),
              title:Text(e['event_type'].toString()),
              subtitle:Text((e['details']??'').toString(),maxLines:2,overflow:TextOverflow.ellipsis),
              trailing:Text(e['created_at'].toString().substring(0,16),style:const TextStyle(fontSize:9)),
            )),
          ],
        )),
      );
    }catch(e){
      notice(e.toString(),isError:true);
    }
  }
  Future<void> createRoomChallenge()async{
    final title=TextEditingController(),description=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تحدي جديد','New challenge')),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:InputDecoration(labelText:tr('عنوان التحدي','Challenge title'))),TextField(controller:description,decoration:InputDecoration(labelText:tr('الوصف','Description')))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('إنشاء','Create')))]));if(ok==true&&title.text.trim().length>=2){try{await Supabase.instance.client.from('room_challenges').insert({'room_id':widget.room['id'],'title':title.text.trim(),'description':description.text.trim(),'created_by':uid});notice(tr('تم إنشاء التحدي.','Challenge created.'));}catch(e){notice(e.toString(),isError:true);}}title.dispose();description.dispose();
  }
  Future<void> sendRoomText()async{
  final value=chatInput.text.trim();
  if(value.isEmpty||sendingChat)return;
  // The room_messages RLS policy permits posting by room followers and owners.
  // Explain that requirement before attempting an insert that would be rejected.
  if(!following&&!widget.isOwner){
    notice(
      tr(
        'تابع الغرفة أولاً حتى تتمكن من إرسال الرسائل.',
        'Follow this room before sending messages.',
      ),
      isError: true,
    );
    return;
  }
  chatInput.clear();
  setState(()=>sendingChat=true);
  try{await data.sendRoomMessage(widget.room['id'],value);}
  catch(e){
    if(mounted){chatInput.text=value;chatInput.selection=TextSelection.collapsed(offset:value.length);}
    notice(tr('تعذر إرسال الرسالة. احتفظت بالنص حتى تعيد المحاولة.','Message failed to send. Your text has been restored so you can retry.'),isError:true);
  }finally{if(mounted)setState(()=>sendingChat=false);}
 }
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
    }).catchError((Object e) async {
      // If the audio publish toggle succeeded but the database state update
      // failed, force the local microphone closed before reporting the error.
      try {
        await VoiceAudioService.instance.setMicrophoneEnabled(false);
      } catch (_) {}
      try {
        await data.setRoomMicMuted(widget.room['id'], true);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _pttPressed = false;
          micOn = false;
        });
        notice(e.toString(), isError: true);
      }
    });
  }

  void showMemberInfo(Map<String, dynamic> member, int seatNumber) {
    final profile = Map<String, dynamic>.from(member['profile'] as Map? ?? const {});
    final name = profile['display_name']?.toString() ?? tr('عضو Alfredo', 'Alfredo member');
    final avatar = profile['avatar_url']?.toString();
    final userCode = profile['user_code']?.toString() ?? '—';
    final staffRole = (member['agency_role'] ?? member['staff_role'] ?? 'member').toString();
    final supportLevel = profile['support_level'] ?? 1;
    final vipLevel = profile['vip_level'] ?? 1;
    final memberId = member['user_id']?.toString() ?? '';
    final isAdminMuted = member['admin_muted'] == true;
    final cosmetics=profile['cosmetics'] as Map? ?? const {};
    final identityCard=cosmetics['identity_card'] as Map?;
    final badge=cosmetics['achievement_badge'] as Map?;
    final profileFrame=(profile['profile_frame']??'default').toString();
    final frameAccent=switch(profileFrame){
      'gold'||'frame_solar_flare'=>_gold,
      'purple'||'frame_void_crown'=>const Color(0xFFB78AFF),
      'diamond'=>const Color(0xFF7BD9FF),
      _=>_purple,
    };
    final canManageTarget = canManageMembers && memberId != uid && (
      myStaffRole=='agent' ? staffRole!='agent' :
      myStaffRole=='assistant' ? (staffRole=='member'||staffRole=='moderator') :
      myStaffRole=='moderator' ? staffRole=='member' :
      widget.isOwner ? staffRole!='agent' : staffRole=='member'
    );
    final canAssignAgencyRank=agencyRoomId!=null&&memberId!=uid&&
      (agencyRoomRole=='agent'?staffRole!='agent':agencyRoomRole=='assistant'&&staffRole=='member');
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
              RoyalAvatarFrame(
                size:76,showCrown:false,accent:frameAccent,
                active:profileFrame!='default',
                animated:profileFrame.startsWith('frame_'),
                child:avatar!=null&&avatar.isNotEmpty
                  ?Image.network(avatar,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:Color(0xFF35105F),child:Icon(Icons.person,color:_gold,size:36)))
                  :const ColoredBox(color:Color(0xFF35105F),child:Icon(Icons.person,color:_gold,size:36)),
              ),
              const SizedBox(height:10),
              Text(name,style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
              const SizedBox(height:5),
              Text('ID: $userCode',style:const TextStyle(color:_gold,fontSize:12)),
              if(profile['is_support_assistant']==true)
                Padding(padding:const EdgeInsets.only(top:7),child:Chip(
                  avatar:const Icon(Icons.support_agent_rounded,size:16,color:Color(0xFF8BE9D2)),
                  label:Text(tr('مساعد الدعم','Support Assistant')),
                  backgroundColor:const Color(0xFF123C3A),
                  labelStyle:const TextStyle(color:Color(0xFF8BE9D2),fontWeight:FontWeight.w900),
                )),
              if(badge!=null)Padding(padding:const EdgeInsets.only(top:7),child:Chip(
                avatar:Icon(badge['asset_key']=='badge_legend'?Icons.workspace_premium_rounded:Icons.military_tech_rounded,size:16,color:_gold),
                label:Text((badge['name']??tr('شارة إنجاز','Achievement badge')).toString()),
                backgroundColor:const Color(0xFF2B1744),labelStyle:const TextStyle(color:_gold,fontWeight:FontWeight.bold),
              )),
              if(identityCard!=null)Container(
                width:double.infinity,margin:const EdgeInsets.only(top:12,bottom:8),padding:const EdgeInsets.all(14),
                decoration:BoxDecoration(
                  gradient:LinearGradient(colors:identityCard['asset_key']=='identity_emperor'
                    ?const [Color(0xFF6B4518),Color(0xFF24160A),Color(0xFF8A5415)]
                    :const [Color(0xFF3D2B75),Color(0xFF170A2E),Color(0xFF28104A)]),
                  borderRadius:BorderRadius.circular(16),border:Border.all(color:_gold.withOpacity(.65)),
                  boxShadow:[BoxShadow(color:_gold.withOpacity(.12),blurRadius:14)],
                ),
                child:Row(children:[
                  const Icon(Icons.badge_rounded,color:_gold,size:28),const SizedBox(width:10),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text((identityCard[widget.english?'name_en':'name']??tr('بطاقة الهوية الشخصية','Personal identity card')).toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                    Text(tr('هوية Alfredo المميزة','Alfredo premium identity'),style:const TextStyle(color:Colors.white70,fontSize:10)),
                  ])),
                  const Icon(Icons.verified_rounded,color:_gold,size:20),
                ]),
              ),
              const SizedBox(height:16),
              _memberInfoRow(Icons.mic,tr('مقعد المايك','Microphone seat'),seatNumber.toString()),
              _memberInfoRow(Icons.diamond_rounded,tr('مستوى الدعم','Support level'),supportLevel.toString()),
              _memberInfoRow(Icons.workspace_premium_rounded,'VIP',vipLevel.toString()),
              _memberInfoRow(Icons.crop_free_rounded,tr('إطار الصورة','Profile frame'),(profile['profile_frame']??'default').toString()),
              _memberInfoRow(Icons.shield_outlined,agencyRoomId==null?tr('رتبة الغرفة','Room role'):tr('رتبة الوكالة','Agency rank'),staffRole),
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
                  if(canAssignAgencyRank)IconButton.filledTonal(
                    tooltip:tr('إدارة رتبة الوكالة','Manage agency rank'),
                    onPressed:(){
                      Navigator.pop(ctx);
                      manageAgencyRank(agencyRoomId!,memberId,staffRole,agencyRoomRole=='agent');
                    },
                    icon:Icon(Icons.verified_rounded,color:staffRole=='assistant'?Colors.redAccent:staffRole=='moderator'?Colors.lightBlueAccent:_gold),
                  ),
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
      final agencyContext=Map<String,dynamic>.from(await Supabase.instance.client.rpc('get_my_agency_room_context',params:{'p_room_id':widget.room['id']}) as Map);
      final resolvedAgencyId=agencyContext['agency_id']?.toString();
      final resolvedAgencyRole=(agencyContext['role']??'member').toString();
      String? agencyOwnerId;
      if(resolvedAgencyId!=null){
        final agencyRow=await Supabase.instance.client.from('agencies').select('owner_id').eq('id',resolvedAgencyId).maybeSingle();
        agencyOwnerId=agencyRow?['owner_id']?.toString();
      }
      for(final member in members){
        member['agency_role']=resolvedAgencyId==null?null:
          (member['user_id']?.toString()==agencyOwnerId?'agent':(member['staff_role']??'member').toString());
      }
      final lockRows=List<Map<String,dynamic>>.from(await Supabase.instance.client.from('room_mic_locks').select('seat_number').eq('room_id',widget.room['id']));
      final lockedMicSeats=lockRows.map((r)=>(r['seat_number'] as num).toInt()).toList();
      final forceMute=me?['admin_muted']==true ||
        (found['mic_locked']==true && (me?['staff_role']??'member')=='member' && !widget.isOwner);
      if(mounted)setState((){
        widget.room.addAll(found);
        widget.room['members']=members;
        widget.room['locked_mic_seats']=lockedMicSeats;
        agencyRoomId=resolvedAgencyId;
        agencyRoomRole=resolvedAgencyRole;
      });
      await _loadRoomMemberCosmetics();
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
    if(agencyRoomRole!='member')return agencyRoomRole;
    for(final m in (widget.room['members'] as List? ?? const [])){
      if(m is Map && m['user_id']==uid) return (m['staff_role']??'member').toString();
    }
    return 'member';
  }
  bool get canManageMembers=>widget.isOwner||myStaffRole=='agent'||myStaffRole=='assistant'||myStaffRole=='moderator';
  bool get canToggleMicLock=>widget.isOwner||(agencyRoomId!=null?(myStaffRole=='agent'||myStaffRole=='assistant'||myStaffRole=='moderator'):myStaffRole=='moderator');
  bool get canUseMic {
    Map? me;
    for(final m in (widget.room['members'] as List? ?? const [])){
      if(m is Map && m['user_id']==uid){me=m;break;}
    }
    return me?['admin_muted']!=true &&
      !(widget.room['mic_locked']==true && myStaffRole=='member' && !widget.isOwner);
  }
  int get micCount=>((widget.room['mic_count'] as num?)?.toInt()??18).clamp(1,30);
  Future<void> manageSettings() async{
    if(!widget.isOwner&&myStaffRole!='assistant'&&myStaffRole!='agent')return;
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
        if(widget.isOwner)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: ClipRRect(borderRadius:BorderRadius.circular(10),child:Image.network(_roomBackgrounds[backgroundKey]??_roomBackgrounds['aurora']!,width:64,height:48,fit:BoxFit.cover)),
            title:Text(tr('خلفية الغرفة','Room background')),
            subtitle:Text(tr('الخلفيات المملوكة من المتجر','Owned backgrounds from the store')),
            trailing:const Icon(Icons.chevron_right),
            onTap:() async {
              final availableBackgrounds=_roomBackgrounds.entries.where((entry)=>entry.key=='aurora'||ownedRoomBackgroundKeys.contains(entry.key)||entry.key==backgroundKey).toList();
              final picked=await showModalBottomSheet<String>(context:ctx,isScrollControlled:true,backgroundColor:_panel,builder:(sheet)=>SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
                Text(tr('اختر خلفية مملوكة','Choose an owned background'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
                const SizedBox(height:12),
                SizedBox(height:320,child:GridView.count(shrinkWrap:true,crossAxisCount:2,mainAxisSpacing:10,crossAxisSpacing:10,childAspectRatio:1.35,children:availableBackgrounds.map((entry)=>InkWell(onTap:()=>Navigator.pop(sheet,entry.key),child:ClipRRect(borderRadius:BorderRadius.circular(14),child:Stack(fit:StackFit.expand,children:[
                  Image.network(entry.value,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:_panel,child:const Icon(Icons.image_not_supported))),
                  if(backgroundKey==entry.key)const Align(alignment:Alignment.topRight,child:Padding(padding:EdgeInsets.all(8),child:Icon(Icons.check_circle,color:_gold))),
                  Align(alignment:Alignment.bottomCenter,child:Container(width:double.infinity,color:Colors.black54,padding:const EdgeInsets.all(6),child:Text(entry.key.replaceAll('_',' ').toUpperCase(),textAlign:TextAlign.center,style:const TextStyle(fontSize:10,fontWeight:FontWeight.bold))))
                ])))).toList())),
                const SizedBox(height:8),
                TextButton(onPressed:()=>Navigator.pop(sheet,'default'),child:Text(tr('الخلفية الافتراضية','Default background')))
              ]))));
              if(picked!=null)ss(()=>backgroundKey=picked);
            },
          )
        else
          ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.wallpaper_rounded,color:_gold),title:Text(tr('خلفية الغرفة','Room background')),subtitle:Text(backgroundKey),enabled:false),
        DropdownButtonFormField<String>(
          value:effect,
          decoration:InputDecoration(labelText:tr('مؤثر الدخول','Entrance effect')),
          items:(<String>{'none','sparkle','gold','purple',...ownedEntranceEffectKeys,if(effect.isNotEmpty)effect}).map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
          onChanged:(v)=>ss(()=>effect=v??'none'),
        ),
        if(widget.isOwner)
          DropdownButtonFormField<String>(
            value:frame,
            decoration:InputDecoration(labelText:tr('إطار المايك','Microphone frame')),
            items:(<String>{'default',...ownedMicFrameKeys,if(frame!='default')frame}).map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
            onChanged:(v)=>ss(()=>frame=v??'default'),
          )
        else
          ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.mic_rounded,color:_gold),title:Text(tr('إطار المايك','Microphone frame')),subtitle:Text(frame),enabled:false),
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
  Future<void> toggleSeatLock(int seatNumber,bool currentlyLocked)async{
    try{
      await Supabase.instance.client.rpc('set_room_mic_seat_lock',params:{
        'p_room_id':widget.room['id'],'p_seat_number':seatNumber,'p_locked':!currentlyLocked,
      });
      await refreshRoom();
      notice(currentlyLocked?tr('تم فتح المايك.','Microphone unlocked.'):tr('تم قفل المايك.','Microphone locked.'));
    }catch(e){notice(e.toString(),isError:true);}
  }

  Future<void> toggleRoomMicLock() async{
    if(!canToggleMicLock){notice(tr('هذه الصلاحية لطاقم الوكالة أو مالك الروم.','Only agency staff or the room owner can lock microphones.'),isError:true);return;}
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
  Future<void> manageAgencyRank(String agencyId,String targetUserId,String currentRole,bool isAgent)async{
    final choices=<String>[];
    if(isAgent){
      if(currentRole!='assistant')choices.add('assistant');
      if(currentRole!='moderator')choices.add('moderator');
      if(currentRole!='member')choices.add('member');
    }else if(currentRole=='member'){
      choices.add('moderator');
    }
    if(choices.isEmpty){notice(tr('لا توجد تغييرات متاحة لهذه الرتبة.','No rank changes are available.'));return;}
    final selected=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      backgroundColor:_panel,
      title:Text(tr('رتبة الوكالة','Agency rank'),style:const TextStyle(color:_gold,fontWeight:FontWeight.bold)),
      content:Column(mainAxisSize:MainAxisSize.min,children:choices.map((role)=>ListTile(
        leading:Icon(role=='assistant'?Icons.verified_user:role=='moderator'?Icons.verified:Icons.person_outline,
          color:role=='assistant'?Colors.redAccent:role=='moderator'?Colors.lightBlueAccent:_muted),
        title:Text(role=='assistant'?tr('تعيين مساعد','Make assistant'):role=='moderator'?tr('تعيين مشرف','Make moderator'):tr('إزالة الرتبة','Remove rank')),
        onTap:()=>Navigator.pop(ctx,role),
      )).toList()),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إلغاء','Cancel')))],
    ));
    if(selected==null)return;
    try{
      if(selected=='member'||(isAgent&&currentRole!='member')){
        await Supabase.instance.client.rpc('set_agency_team_role',params:{
          'p_agency_id':agencyId,'p_target_user_id':targetUserId,'p_role':selected,
        });
        try{
          await Supabase.instance.client.functions.invoke('livekit-room-control',body:{
            'room_id':widget.room['id'],'action':'sync_permissions',
          });
        }catch(e){debugPrint('Agency rank LiveKit sync: $e');}
        notice(tr('تم تحديث رتبة الوكالة مباشرة.','Agency rank updated immediately.'));
      }else{
        await Supabase.instance.client.rpc('invite_agency_team_role',params:{
          'p_agency_id':agencyId,'p_target_user_id':targetUserId,'p_role':selected,'p_room_id':widget.room['id'],
        });
        notice(tr('تم إرسال دعوة الرتبة في الخاص.','Rank invitation sent in direct messages.'));
      }
      await refreshRoom();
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
        Container(
          width:double.infinity,
          padding:const EdgeInsets.all(12),
          decoration:BoxDecoration(color:_purple.withOpacity(.12),borderRadius:BorderRadius.circular(14),border:Border.all(color:_purple.withOpacity(.28))),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(tr('صلاحيات طاقم الغرفة','Room staff permissions'),style:const TextStyle(fontWeight:FontWeight.bold,color:_gold)),
            const SizedBox(height:6),
            Text(tr('المساعد: إدارة الأعضاء والإعدادات والاطلاع على سجل نشاط الروم العام، ويمكنه ترقية العضو العادي إلى مشرف. لا يستطيع تعديل رتبة مساعد آخر أو الوكيل.','Assistant: manage members and room settings, view general room activity, and promote regular members to moderator. Cannot change another assistant or the agent.'),style:const TextStyle(fontSize:11,color:_muted)),
            const SizedBox(height:4),
            Text(tr('المشرف: طرد العضو العادي أو إنزاله من المايك والتحكم بقفل المايكات. لا يملك صلاحية الكتم أو تعيين الطاقم أو تعديل رتبهم.','Moderator: kick regular members, remove them from the mic, and control microphone lock. Cannot mute members, appoint staff, or change staff ranks.'),style:const TextStyle(fontSize:11,color:_muted)),
            const SizedBox(height:4),
            Text(tr('المالك وحده يعيّن المساعدين ويزيل رتب الطاقم.','Only the room owner appoints assistants and removes staff roles.'),style:const TextStyle(fontSize:11,color:_muted)),
          ]),
        ),
        const SizedBox(height:12),
        if(members.isEmpty)Text(tr('لا يوجد أعضاء حالياً.','No members yet.')),
        ...members.where((m)=>m['user_id']!=uid).map((m){
          final profile=m['profile'] as Map<String,dynamic>?;
          final memberId=m['user_id'].toString();
          final memberName=(profile?['display_name']??'Member').toString();
          final staff=(m['agency_role']??m['staff_role']??'member').toString();
          final seat=m['seat_number'];
          final canModerateTarget=agencyRoomId==null
            ? (widget.isOwner||staff=='member')
            : (agencyRoomRole=='agent'?staff!='agent':
               agencyRoomRole=='assistant'?(staff=='member'||staff=='moderator'):
               agencyRoomRole=='moderator'?staff=='member':
               widget.isOwner&&staff!='agent');
          return ListTile(
            leading:CircleAvatar(backgroundImage:(profile?['avatar_url']??'').toString().isNotEmpty?NetworkImage(profile!['avatar_url']):null,child:(profile?['avatar_url']??'').toString().isEmpty?const Icon(Icons.person):null),
            title:Text(memberName),
            subtitle:Text('${staff} • ${seat==null?tr('مستمع','Listener'):tr('على المايك','On mic')}',style:const TextStyle(color:_muted,fontSize:11)),
            trailing:Row(mainAxisSize:MainAxisSize.min,children:[
              PopupMenuButton<String>(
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
                if(agencyRoomId==null){
                  if(widget.isOwner){
                    if(staff!='assistant')items.add(PopupMenuItem(value:'assistant',child:Text(tr('تعيين مساعد','Make assistant'))));
                    if(staff!='moderator')items.add(PopupMenuItem(value:'moderator',child:Text(tr('تعيين مشرف','Make moderator'))));
                    if(staff!='member')items.add(PopupMenuItem(value:'member',child:Text(tr('إزالة رتبة الإشراف','Remove staff role'))));
                  }else if(myStaffRole=='assistant'&&staff=='member'){
                    items.add(PopupMenuItem(value:'moderator',child:Text(tr('تعيين مشرف','Make moderator'))));
                  }
                }
                if(canModerateTarget&&seat!=null)items.add(PopupMenuItem(value:'remove_mic',child:Text(tr('إنزال من المايك','Remove from mic'))));
                if(canModerateTarget){
                  if(agencyRoomId==null||myStaffRole!='moderator'){
                    items.add(PopupMenuItem(value:m['admin_muted']==true?'unmute':'mute',child:Text(m['admin_muted']==true?tr('إلغاء الكتم الإداري','Unmute member'):tr('كتم العضو','Mute member'))));
                  }
                  items.add(PopupMenuItem(value:'kick',child:Text(tr('طرد مع تحديد المدة','Kick with duration'),style:TextStyle(color:Theme.of(ctx).colorScheme.error))));
                  if(seat==null)items.add(PopupMenuItem(value:'speaker',child:Text(tr('منح المايك','Give microphone'))));
                }
                return items;
              },
            ),
            ]),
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
      final chosen=await showModalBottomSheet<Map<String,dynamic>>(
        context:context,backgroundColor:Colors.transparent,
        barrierColor:Colors.black.withOpacity(.72),isScrollControlled:true,
        builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>SafeArea(child:Container(
          height:MediaQuery.of(ctx).size.height*.64,
          padding:const EdgeInsets.fromLTRB(18,10,18,18),
          decoration:BoxDecoration(
            gradient:const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF29104F),Color(0xFF10051F),Color(0xFF090316)]),
            borderRadius:const BorderRadius.vertical(top:Radius.circular(28)),
            border:Border.all(color:const Color(0xB8C084FC),width:1.25),
            boxShadow:[BoxShadow(color:const Color(0xFF9333EA).withOpacity(.30),blurRadius:28,spreadRadius:2)],
          ),
          child:Column(children:[
            Container(width:46,height:4,decoration:BoxDecoration(color:const Color(0xFFB58CFF).withOpacity(.65),borderRadius:BorderRadius.circular(8))),
            const SizedBox(height:14),
            Row(children:[
              Container(width:42,height:42,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.25),blurRadius:14)]),child:const Icon(Icons.card_giftcard_rounded,color:Color(0xFF24160A))),
              const SizedBox(width:10),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(tr('إرسال هدية','Send a gift'),style:const TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.w900)),
                Text(tr('اختار هديتك والشخص اللي تريد تهدي له','Choose a gift and its recipient'),style:TextStyle(color:Colors.white.withOpacity(.65),fontSize:10)),
              ])),
              IconButton(onPressed:()=>Navigator.pop(ctx),icon:const Icon(Icons.close_rounded,color:Colors.white70)),
            ]),
            const SizedBox(height:14),
            DropdownButtonFormField<String>(
              value:recipient,dropdownColor:const Color(0xFF1B0B35),
              style:const TextStyle(color:Colors.white,fontSize:13),
              decoration:InputDecoration(
                labelText:tr('المستلم','Recipient'),labelStyle:const TextStyle(color:Color(0xFFD8B4FE)),
                prefixIcon:const Icon(Icons.person_rounded,color:Color(0xFFFBBF24)),
                filled:true,fillColor:const Color(0xCC090316),
                contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:12),
                enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0x887C3AED))),
                focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0xFFFFC857),width:1.4)),
              ),
              items:members.map((m){final p=m['profile'] as Map<String,dynamic>?;return DropdownMenuItem(value:m['user_id'].toString(),child:Text((p?['display_name']??'Member').toString()));}).toList(),
              onChanged:(v)=>ss(()=>recipient=v??recipient),
            ),
            const SizedBox(height:14),
            Row(children:[
              Text(tr('الهدايا المتاحة','Available gifts'),style:const TextStyle(color:Colors.white,fontSize:14,fontWeight:FontWeight.w800)),
              const Spacer(),
              Text('${gifts.length} ${tr('هدية','gifts')}',style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:10)),
            ]),
            const SizedBox(height:10),
            Expanded(child:GridView.builder(
              itemCount:gifts.length,
              gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:.92),
              itemBuilder:(context,index){
                final g=Map<String,dynamic>.from(gifts[index] as Map);
                return Material(color:Colors.transparent,child:InkWell(
                  borderRadius:BorderRadius.circular(18),
                  onTap:()=>Navigator.pop(ctx,{'recipient':recipient,'gift':g['id']}),
                  child:Ink(decoration:BoxDecoration(
                    gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xE62B1252),Color(0xF20D061B)]),
                    borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x887C3AED),width:1.1),
                    boxShadow:[BoxShadow(color:const Color(0xFF9333EA).withOpacity(.16),blurRadius:12)],
                  ),child:Padding(padding:const EdgeInsets.all(8),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                    Container(width:42,height:42,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B),Color(0xFFB7791F)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.24),blurRadius:12)]),child:const Icon(Icons.card_giftcard_rounded,color:Color(0xFF24160A),size:21)),
                    const SizedBox(height:8),
                    Text(g['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w800)),
                    const SizedBox(height:4),
                    Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                      const Icon(Icons.toll_rounded,color:Color(0xFFFFD166),size:13),const SizedBox(width:3),
                      Flexible(child:Text(g['coin_price'].toString()+' coins',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Color(0xFFFFD166),fontSize:9,fontWeight:FontWeight.w700))),
                    ]),
                  ]))),
                ));
              },
            )),
          ]),
        ))),
      );
      if(chosen==null)return;
      final requestPayload='${widget.room['id']}:${chosen['recipient']}:${chosen['gift']}';
      final requestKey=_giftRequestKeys.putIfAbsent(requestPayload,()=>'${uid}_${DateTime.now().microsecondsSinceEpoch}');
      await Supabase.instance.client.rpc('send_gift',params:{
        'p_recipient_id':chosen['recipient'],'p_gift_id':chosen['gift'],'p_quantity':1,
        'p_room_id':widget.room['id'],'p_request_key':requestKey,
      });
      _giftRequestKeys.remove(requestPayload);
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
  Future<void> leave() async {
    if (_didLeave) return;
    _didLeave = true;

    // Disconnecting LiveKit and leaving the Supabase room are independent
    // cleanup operations. A LiveKit failure must never skip membership cleanup.
    try {
      await VoiceAudioService.instance.disconnect();
    } catch (e) {
      debugPrint('LiveKit disconnect during room exit failed: $e');
    }

    try {
      try {
        final gameRows = await Supabase.instance.client
            .from('room_game_players')
            .select('game_id,room_games!inner(room_id)')
            .eq('user_id', uid)
            .eq('room_games.room_id', widget.room['id']);
        for (final row in gameRows) {
          await Supabase.instance.client.rpc('leave_room_game', params: {
            'p_game_id': row['game_id'],
          });
        }
      } catch (gameError) {
        debugPrint('Room game cleanup failed during room exit: $gameError');
      }
      await data.leaveRoom(widget.room['id']);
    } catch (e) {
      // Let dispose() make one final best-effort membership cleanup attempt.
      _didLeave = false;
      debugPrint('Supabase room leave failed: $e');
      notice(
        tr(
          'تعذر تحديث عضويتك في الغرفة. نحاول تنظيف العضوية مرة أخرى.',
          'Could not update your room membership. Retrying cleanup.',
        ),
        isError: true,
      );
    }

    if (mounted) Navigator.pop(context);
  }
  Future<void> openRoomGames() async {
    await showRoomGamesPanel(context: context, roomId: widget.room['id'].toString(), userId: uid, english: widget.english);
  }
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
        onGames: openRoomGames,
        onShare: shareRoomInvite,
        onGift: sendGift,
        onSettings: manageSettings,
        onManageMembers: manageMembers,
        onLeave: leave,
        onToggleMicLock: toggleRoomMicLock,
        onToggleSeatLock: toggleSeatLock,
      ),
    );
  }

}
