import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../services/app_theme.dart';
import '../services/app_data_service.dart';
import '../widgets/home_dashboard.dart' show HomeDashboard;
import 'rooms_screen.dart';
import 'community_screen.dart';
import 'profile_screen.dart';
import 'create_post_screen.dart';
import '../widgets/royal_avatar_frame.dart';

const _bg=AlfredoTokens.background,_panel=AlfredoTokens.surface,_purple=AlfredoTokens.primary,_gold=AlfredoTokens.gold,_muted=AlfredoTokens.textSecondary;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override State<HomeScreen> createState()=>_HomeScreenState();
}
class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin{
  final data=AppDataService.instance;
  int tab=4, friendsSection=0, _loadGeneration=0; bool en=false,loading=false;
  final Set<String> _openingRoomIds = <String>{};
  bool _savingLanguage = false;
  final Set<String> _openingChatIds = <String>{};
  late final AnimationController _tabController;
  late final Animation<double> _tabFade;
  late final Animation<Offset> _tabSlide;
  List<Map<String,dynamic>> people=[],conversations=[],rooms=[];
  Map<String,dynamic>? profile; Map<String,dynamic> progress={}; String role='member'; int followers=0,followingCount=0; Map<String,dynamic>? accountRestriction;
  String tr(String a,String b)=>en?b:a;
  @override void initState(){
    super.initState();
    _tabController=AnimationController(vsync:this,duration:const Duration(milliseconds:240),value:1);
    _tabFade=CurvedAnimation(parent:_tabController,curve:Curves.easeOutCubic);
    _tabSlide=Tween<Offset>(begin:const Offset(.025,0),end:Offset.zero).animate(_tabFade);
    loadAll();
  }
  @override void dispose(){_tabController.dispose();super.dispose();}
  Future<void> changeTab(int index,{int? friendsTab}) async{
    if(friendsTab!=null&&friendsTab!=friendsSection)setState(()=>friendsSection=friendsTab);
    if(index==tab)return;
    await _tabController.reverse();
    if(!mounted)return;
    setState(()=>tab=index);
    await _tabController.forward();
  }
  Future<void> loadAll() async{
    if(!mounted)return;
    final generation=++_loadGeneration;
    setState(()=>loading=true);
    try{
      final status=await Supabase.instance.client.rpc('get_my_account_status');
      if(status is Map && status['banned']==true){
        if(mounted&&generation==_loadGeneration)setState(()=>accountRestriction=Map<String,dynamic>.from(status));
        return;
      }
      if(mounted&&generation==_loadGeneration)setState(()=>accountRestriction=null);
      final directory=await data.fetchDirectory();
      final recentChats=await data.fetchConversations();
      final roomRows=await data.fetchRooms();
      final ownProfile=await Supabase.instance.client.from('profiles').select('user_code,display_name,bio,avatar_url,cover_url,country_iso,date_of_birth,created_at,theme_mode,app_language,support_level,vip_level,profile_frame').eq('id',data.userId).single();
      final currentRole=await Supabase.instance.client.rpc('get_current_role');
      final ownProgress=await data.fetchMyProgress();
      final followerRows=await Supabase.instance.client.from('user_follows').select('follower_id').eq('followed_id',data.userId);
      final followingRows=await Supabase.instance.client.from('user_follows').select('followed_id').eq('follower_id',data.userId);
      if(mounted&&generation==_loadGeneration)setState(() {
        people=directory;
        conversations=recentChats;
        rooms=roomRows;
        profile=Map<String,dynamic>.from(ownProfile);
        progress=ownProgress;
        followers=(followerRows as List).length;
        followingCount=(followingRows as List).length;
        role=currentRole.toString();
        en=ownProfile['app_language']=='en';
        appThemeMode.value=ownProfile['theme_mode']=='light'?ThemeMode.light:ownProfile['theme_mode']=='system'?ThemeMode.system:ThemeMode.dark;
      });
    }catch(e){
      debugPrint('Home data load: $e');
      if(mounted&&generation==_loadGeneration)notice(tr('تعذر تحديث بعض بيانات الواجهة. تحقق من الاتصال وحاول مجدداً.','Some home data could not be refreshed. Check your connection and try again.'));
    }finally{
      if(mounted&&generation==_loadGeneration)setState(()=>loading=false);
    }
  }
  void notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> toggleLanguage() async{
    if(_savingLanguage)return;
    _savingLanguage=true;
    final previous=en;
    final next=!previous;
    if(mounted)setState(()=>en=next);
    try{
      await data.updatePreferences(theme:(profile?['theme_mode']??'dark').toString(),language:next?'en':'ar');
      if(mounted) setState(()=>profile={...?profile,'app_language':next?'en':'ar'});
    }catch(e){
      if(mounted){setState(()=>en=previous);notice(tr('تعذر حفظ اللغة. حاول مرة أخرى.','Could not save language. Please try again.'));}
    }finally{
      _savingLanguage=false;
    }
  }
  void openRooms(){changeTab(2);}
  void openCommunity(){changeTab(1);}
  void openFriendsChats(){changeTab(5,friendsTab:1);}
  void openNotifications()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>NotificationsScreen(english:en)));
  Future<void> openSearch() async{await loadAll();if(!mounted)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>GlobalSearchScreen(english:en,rooms:rooms,onOpenChat:startChat,onOpenRoom:openRoomFromSearch)));}
  Future<void> openRoomFromSearch(Map<String,dynamic> room) async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null){notice(tr('انتهت جلسة الدخول. سجّل الدخول من جديد.','Your session has expired. Please sign in again.'));return;}
    final roomId=room['id']?.toString();
    if(roomId==null||roomId.isEmpty){notice(tr('تعذر تحديد الغرفة المطلوبة.','Could not identify the selected room.'));return;}
    String? code;
    if(room['is_locked']==true && room['owner_id']!=user.id){
      final controller=TextEditingController();
      final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(tr('الروم مقفل','Locked room')),
        content:TextField(controller:controller,obscureText:true,keyboardType:TextInputType.visiblePassword,decoration:InputDecoration(labelText:tr('رمز الروم','Room code'))),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('دخول','Join'))),
        ],
      ));
      if(accepted!=true){controller.dispose();return;}
      code=controller.text.trim();controller.dispose();
      if(code.isEmpty){notice(tr('أدخل رمز الغرفة أولاً.','Enter the room code first.'));return;}
    }
    if(!_openingRoomIds.add(roomId))return;
    try{
      await data.joinRoom(roomId,accessCode:code);
      final fresh=await data.fetchRooms();
      Map<String,dynamic>? updated;
      for(final candidate in fresh){if(candidate['id']?.toString()==roomId){updated=candidate;break;}}
      if(updated==null){notice(tr('تم تحديث حالة الغرفة. حدّث القائمة وحاول مجدداً.','The room list changed. Refresh and try again.'));await loadAll();return;}
      if(!mounted)return;
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>VoiceRoomScreen(
        room:updated!,english:en,isOwner:room['owner_id']==user.id,
      )));
      await loadAll();
    }catch(e){
      final message=e.toString();
      if(message.contains('ROOM_CODE_REQUIRED')||message.contains('ROOM_CODE_INVALID')){
        notice(tr('رمز الغرفة غير صحيح.','The room code is incorrect.'));
      }else if(message.contains('ROOM_FULL')||message.contains('ROOM_CAPACITY')){
        notice(tr('الغرفة ممتلئة حالياً.','This room is currently full.'));
      }else if(message.contains('ROOM_NOT_OPEN')||message.contains('ROOM_NOT_FOUND')){
        notice(tr('هذه الغرفة لم تعد متاحة. حدّث القائمة.','This room is no longer available. Refresh the list.'));
        await loadAll();
      }else{
        notice(tr('تعذر الدخول إلى الغرفة. تحقق من الاتصال وحاول مجدداً.','Could not join the room. Check your connection and try again.'));
        debugPrint('Open room failed: $e');
      }
    }finally{
      _openingRoomIds.remove(roomId);
    }
  }
  Future<void> openConversation(Map<String,dynamic> conversation) async{
    final person=conversation['person'] as Map<String,dynamic>?;
    if(person==null)return;
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>ChatScreen(conversationId:conversation['id'] as String,person:person,english:en)));await loadAll();
  }
  Future<void> startChat(Map<String,dynamic> person) async{
    final memberId=person['user_id']?.toString();
    if(memberId==null||memberId.isEmpty||!_openingChatIds.add(memberId))return;
    try{
      final id=await data.getOrCreateDirectConversation(memberId);
      if(!mounted)return;
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>ChatScreen(conversationId:id,person:person,english:en)));
      await loadAll();
    }catch(e){
      if(mounted)notice(tr('تعذر فتح المحادثة. قد تكون المراسلة غير متاحة لهذا العضو حالياً.','Could not open this conversation. Messaging may not be available for this member right now.'));
      debugPrint('Open direct chat failed: $e');
    }finally{
      _openingChatIds.remove(memberId);
    }
  }
  @override Widget build(BuildContext context){
    final u=Supabase.instance.client.auth.currentUser;
    final account=(profile?['display_name'] as String?)?.trim().isNotEmpty==true?profile!['display_name']:((profile?['user_code']??u?.phone??'Member').toString());
    return Directionality(textDirection:en?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:SafeArea(child:accountRestriction!=null?accountBlocked():FadeTransition(opacity:_tabFade,child:SlideTransition(position:_tabSlide,child:IndexedStack(index:tab,children:[
        me(account.toString()),
        CommunityScreen(english:en),
        RoomsScreen(english:en,onNotifications:openNotifications,onSearch:openSearch),
        GamesHubScreen(english:en),
        trending(account.toString()),
        FriendsHubScreen(key:ValueKey(friendsSection),english:en,initialTab:friendsSection,conversations:conversations,onOpenConversation:openConversation,onChanged:loadAll),
      ])))),
      bottomNavigationBar:SafeArea(
        top:false,
        child:Padding(
          padding:const EdgeInsets.fromLTRB(14,4,14,8),
          child:ClipRRect(
            borderRadius:BorderRadius.circular(30),
            child:BackdropFilter(
              filter:ui.ImageFilter.blur(sigmaX:18,sigmaY:18),
              child:Container(
                height:72,
                decoration:BoxDecoration(
                  color:Theme.of(context).brightness==Brightness.dark?const Color(0xD9262259):const Color(0xEFFFFFFF),
                  borderRadius:BorderRadius.circular(30),
                  boxShadow:[BoxShadow(color:Colors.black.withOpacity(.14),blurRadius:24,offset:const Offset(0,8))],
                ),
                child:Row(children:[
                  _navItem(Icons.person_outline_rounded,tr('الملف','Profile'),0),
                  _navItem(Icons.people_alt_outlined,tr('المجتمع','Community'),1),
                  _navItem(Icons.graphic_eq_rounded,tr('الرومات','Rooms'),2),
                  _navItem(Icons.sports_esports_rounded,tr('الألعاب','Games'),3),
                  _navItem(Icons.home_rounded,tr('الرئيسية','Home'),4),
                  _navItem(Icons.group_outlined,tr('الأصدقاء','Friends'),5),
                ]),
              ),
            ),
          ),
        ),
      )
    ));
  }
  Widget _navItem(IconData icon,String label,int index){
    final selected=tab==index;
    final color=selected?_gold:(Theme.of(context).brightness==Brightness.dark?const Color(0xFFBDB9DD):const Color(0xFF77718F));
    return Expanded(child:InkWell(
      onTap:()=>changeTab(index),
      child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
        Icon(icon,color:color,size:22),
        const SizedBox(height:4),
        Text(label,style:TextStyle(color:color,fontSize:9,fontWeight:selected?FontWeight.w800:FontWeight.w500)),
      ]),
    ));
  }
  Widget accountBlocked()=>Center(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[
    const Icon(Icons.gpp_bad_outlined,size:58,color:AlfredoTokens.errorDark),
    const SizedBox(height:14),Text(tr('تم تقييد هذا الحساب','This account is restricted'),style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),Text((accountRestriction?['reason']??'').toString(),textAlign:TextAlign.center,style:const TextStyle(color:_muted)),
    const SizedBox(height:16),FilledButton(onPressed:loadAll,child:Text(tr('تحديث الحالة','Refresh status')))
  ])));
  Widget header(String title,String sub)=>Padding(padding:const EdgeInsets.fromLTRB(18,14,18,16),child:Row(children:[IconButton(onPressed:openNotifications,icon:const Icon(Icons.notifications_none,color:_gold)),IconButton(tooltip:tr('بحث عن شخص','Find people'),onPressed:openSearch,icon:const Icon(Icons.search_rounded,color:_gold)),IconButton(onPressed:toggleLanguage,tooltip:tr('تغيير اللغة','Change language'),icon:const Icon(Icons.language,color:_gold)),const SizedBox(width:8),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900,letterSpacing:.3)),Text(sub,style:const TextStyle(color:_muted,fontSize:11))])),const SizedBox(width:10),Container(width:46,height:46,decoration:BoxDecoration(borderRadius:BorderRadius.circular(15),gradient:const LinearGradient(colors:[Color(0xFFCE63FF),Color(0xFF7624C8)],begin:Alignment.topLeft,end:Alignment.bottomRight),boxShadow:[BoxShadow(color:_purple.withOpacity(.28),blurRadius:16,offset:const Offset(0,5))]),child:const Icon(Icons.graphic_eq_rounded,color:Colors.white,size:27))]));
  Widget trending(String account)=>HomeDashboard(
    english:en,
    account:account,
    profile:profile??const <String,dynamic>{},
    progress:progress,
    rooms:rooms,
    people:people,
    loading:loading,
    onOpenRooms:openRooms,
    onGames:()=>changeTab(3),
    onOpenRoom:openRoomFromSearch,
    onSearch:openSearch,
    onMessages:openFriendsChats,
    onMember:startChat,
    onNotifications:openNotifications,
    onLanguage:toggleLanguage,
    onVip:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>VipScreen(english:en))),
    onStore:()async{
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>StoreScreen(english:en)));
      if(mounted)await loadAll();
    },
    onRefresh:loadAll,
    onCommunity:openCommunity,
    onProfile:()=>changeTab(0),
  );
  Widget searchMembers()=>MemberSearchPanel(english:en,onOpenChat:startChat);
  Widget me(String account)=>ProfileScreen(
    english:en,accountName:account,profile:profile??const <String,dynamic>{},
    progress:progress,followers:followers,following:followingCount,role:role,
    onEdit:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>EditProfileScreen(english:en)));if(mounted)await loadAll();},
    onAssets:()async{await Navigator.push(context,MaterialPageRoute(builder:(_)=>AssetsScreen(english:en)));if(mounted)await loadAll();},
    onSupport:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>VipScreen(english:en,showSupport:true))),
    onVip:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>VipScreen(english:en))),
    onNotifications:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>NotificationsScreen(english:en))),
    onSettings:()async{final lang=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>SettingsScreen(english:en)));if(lang!=null&&mounted){setState(()=>en=lang);await loadAll();}},
    onAdmin:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>AdminScreen(english:en,role:role))),
  );

}

class FriendsHubScreen extends StatefulWidget {
  const FriendsHubScreen({super.key,required this.english,required this.initialTab,required this.conversations,required this.onOpenConversation,required this.onChanged});
  final bool english;
  final int initialTab;
  final List<Map<String,dynamic>> conversations;
  final Future<void> Function(Map<String,dynamic>) onOpenConversation;
  final Future<void> Function() onChanged;
  @override State<FriendsHubScreen> createState()=>_FriendsHubScreenState();
}
class _FriendsHubScreenState extends State<FriendsHubScreen>{
  int tab=0;
  bool loading=true;
  List<Map<String,dynamic>> requests=[];
  String tr(String a,String b)=>widget.english?b:a;
  @override void initState(){super.initState();tab=widget.initialTab;load();}
  Future<void> load()async{
    setState(()=>loading=true);
    try{final rows=await AppDataService.instance.fetchIncomingMessageRequests();if(mounted)setState(()=>requests=rows);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> respond(Map<String,dynamic> request,bool accept)async{
    try{
      await AppDataService.instance.respondMessageRequest(request['id'].toString(),accept:accept);
      await widget.onChanged();
      await load();
      if(accept){
        final sender=request['sender'] as Map<String,dynamic>?;
        final senderId=sender?['user_id']?.toString();
        final chats=await AppDataService.instance.fetchConversations();
        for(final chat in chats){
          final person=chat['person'] as Map<String,dynamic>?;
          if(person?['user_id']?.toString()==senderId){if(mounted)await widget.onOpenConversation(chat);break;}
        }
      }
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  @override Widget build(BuildContext context)=>Directionality(
    textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
    child:Scaffold(
      backgroundColor:const Color(0xFF090316),
      appBar:AppBar(
        backgroundColor:const Color(0xFF130629),
        foregroundColor:Colors.white,
        elevation:0,
        title:Text(tr('الأعضاء والأصدقاء','Members & Friends'),style:const TextStyle(fontWeight:FontWeight.w900)),
        actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh_rounded,color:_gold))],
      ),
      body:Container(
        decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),Color(0xFF090316)],stops:[0,.42,1])),
        child:Column(children:[
          Padding(padding:const EdgeInsets.fromLTRB(14,14,14,12),child:Container(
            padding:const EdgeInsets.all(5),
            decoration:BoxDecoration(color:const Color(0xD9090316),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x887C3AED)),boxShadow:[BoxShadow(color:_purple.withOpacity(.18),blurRadius:16)]),
            child:Row(children:[
              Expanded(child:_friendsTab(tr('الطلبات','Requests')+' ${requests.length}',tab==0,()=>setState(()=>tab=0))),
              Expanded(child:_friendsTab(tr('الأصدقاء','Friends')+' ${widget.conversations.length}',tab==1,()=>setState(()=>tab=1))),
            ]),
          )),
          Expanded(child:loading
            ?const Center(child:CircularProgressIndicator(color:_gold))
            :tab==0
              ?requests.isEmpty
                ?Center(child:Text(tr('ما عندك طلبات حالياً.','No requests right now.'),style:const TextStyle(color:Colors.white70)))
                :ListView.separated(
                  padding:const EdgeInsets.fromLTRB(14,0,14,20),itemCount:requests.length,separatorBuilder:(_,__)=>const SizedBox(height:10),
                  itemBuilder:(context,index){
                    final r=requests[index];final p=r['sender'] as Map<String,dynamic>?;
                    final avatarUrl=p?['avatar_url']?.toString();
                    return Container(
                      padding:const EdgeInsets.all(14),
                      decoration:BoxDecoration(
                        gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xE6291252),Color(0xF20D061B)]),
                        borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0x887C3AED),width:1.1),
                        boxShadow:[BoxShadow(color:_purple.withOpacity(.18),blurRadius:14)],
                      ),
                      child:Column(children:[
                        Row(children:[
                          Container(padding:const EdgeInsets.all(2),decoration:const BoxDecoration(shape:BoxShape.circle,gradient:LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)])),child:CircleAvatar(radius:24,backgroundColor:const Color(0xFF170A2E),backgroundImage:avatarUrl!=null&&avatarUrl.isNotEmpty?NetworkImage(avatarUrl):null,child:avatarUrl==null||avatarUrl.isEmpty?const Icon(Icons.person,color:Colors.white):null)),
                          const SizedBox(width:11),
                          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                            Text((p?['display_name']??'Member').toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:14)),
                            Text('ID: ${p?['user_code']??''}',style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:10)),
                          ])),
                          const Icon(Icons.person_add_alt_1_rounded,color:_gold),
                        ]),
                        if((r['message']??'').toString().trim().isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Align(alignment:AlignmentDirectional.centerStart,child:Text(r['message'].toString(),style:const TextStyle(color:Colors.white70)))),
                        Row(children:[
                          Expanded(child:OutlinedButton(
                            style:OutlinedButton.styleFrom(foregroundColor:const Color(0xFFD8B4FE),side:const BorderSide(color:_purple),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),
                            onPressed:()=>respond(r,false),child:Text(tr('رفض','Decline')),
                          )),
                          const SizedBox(width:9),
                          Expanded(child:FilledButton(
                            style:FilledButton.styleFrom(backgroundColor:const Color(0xFFF59E0B),foregroundColor:const Color(0xFF24160A),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),
                            onPressed:()=>respond(r,true),child:Text(tr('قبول وفتح الخاص','Accept & chat'),style:const TextStyle(fontWeight:FontWeight.w900)),
                          )),
                        ]),
                      ]),
                    );
                  },
                )
              :widget.conversations.isEmpty
                ?Center(child:Text(tr('ما عندك محادثات بعد.','No conversations yet.'),style:const TextStyle(color:Colors.white70)))
                :ListView.separated(
                  padding:const EdgeInsets.fromLTRB(14,0,14,20),itemCount:widget.conversations.length,separatorBuilder:(_,__)=>const SizedBox(height:9),
                  itemBuilder:(context,index){
                    final chat=widget.conversations[index];final p=chat['person'] as Map<String,dynamic>?;
                    final avatarUrl=p?['avatar_url']?.toString();
                    return Material(color:Colors.transparent,child:InkWell(
                      borderRadius:BorderRadius.circular(18),onTap:()=>widget.onOpenConversation(chat),
                      child:Container(
                        padding:const EdgeInsets.all(12),
                        decoration:BoxDecoration(color:const Color(0xD9170A2E),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x777C3AED)),boxShadow:[BoxShadow(color:_purple.withOpacity(.12),blurRadius:12)]),
                        child:Row(children:[
                          Container(padding:const EdgeInsets.all(2),decoration:const BoxDecoration(shape:BoxShape.circle,gradient:LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)])),child:CircleAvatar(radius:23,backgroundColor:const Color(0xFF170A2E),backgroundImage:avatarUrl!=null&&avatarUrl.isNotEmpty?NetworkImage(avatarUrl):null,child:avatarUrl==null||avatarUrl.isEmpty?const Icon(Icons.person,color:Colors.white):null)),
                          const SizedBox(width:11),
                          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                            Text((p?['display_name']??'Member').toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                            const SizedBox(height:3),
                            Text((chat['last_message'] as Map?)?['body']?.toString()??tr('ابدأ المحادثة','Start chatting'),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Color(0xFFB9A8D4),fontSize:11)),
                          ])),
                          const Icon(Icons.chevron_right_rounded,color:_gold),
                        ]),
                      ),
                    ));
                  },
                ),
          ),
        ]),
      ),
    ),
  );
  Widget _friendsTab(String label,bool selected,VoidCallback onTap)=>InkWell(onTap:onTap,borderRadius:BorderRadius.circular(14),child:AnimatedContainer(
    duration:const Duration(milliseconds:180),padding:const EdgeInsets.symmetric(vertical:11,horizontal:8),
    decoration:BoxDecoration(
      gradient:selected?const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFFFFE79A),Color(0xFFF59E0B),Color(0xFFD97706)]):null,
      color:selected?null:Colors.transparent,borderRadius:BorderRadius.circular(14),
      boxShadow:selected?[BoxShadow(color:const Color(0xFFF59E0B).withOpacity(.22),blurRadius:12)]:const [],
    ),
    child:Text(label,textAlign:TextAlign.center,style:TextStyle(color:selected?const Color(0xFF24160A):Colors.white70,fontWeight:FontWeight.w900,fontSize:12)),
  ));
}

class GamesHubScreen extends StatelessWidget {
  const GamesHubScreen({super.key,required this.english});
  final bool english;
  @override Widget build(BuildContext context)=>Directionality(
    textDirection:english?TextDirection.ltr:TextDirection.rtl,
    child:Scaffold(
      appBar:AppBar(title:Text(english?'Games':'الألعاب')),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF39205F),Color(0xFF17364D)])),child:Row(children:[
          const Icon(Icons.sports_esports_rounded,color:_gold,size:40),const SizedBox(width:12),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(english?'Play together':'العبوا سوا',style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w900)),
            Text(english?'Room games and social challenges':'ألعاب جماعية وتحديات داخل الرومات',style:const TextStyle(color:Colors.white70,fontSize:11)),
          ])),
        ])),
        const SizedBox(height:16),
        _gameCard(context,Icons.casino_rounded,english?'Dice room':'النرد',english?'A quick room dice game':'لعبة نرد سريعة داخل الروم'),
        _gameCard(context,Icons.quiz_rounded,english?'Quick questions':'تحدي الأسئلة',english?'Fun questions for room members':'أسئلة خفيفة لأعضاء الروم'),
        _gameCard(context,Icons.extension_rounded,english?'Party games':'ألعاب جماعية',english?'Social games for friends':'ألعاب اجتماعية للأصدقاء'),
        const SizedBox(height:8),
        Text(english?'Game modes will be enabled as each game is connected.':'راح نفعل الألعاب تباعاً بعد ربط كل لعبة بوظيفتها.',textAlign:TextAlign.center,style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.55),fontSize:11)),
      ]),
    ),
  );
  Widget _gameCard(BuildContext context,IconData icon,String title,String subtitle)=>Container(
    margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(14),
    decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(18),border:Border.all(color:Theme.of(context).dividerColor.withOpacity(.45))),
    child:Row(children:[
      Container(width:44,height:44,decoration:BoxDecoration(shape:BoxShape.circle,color:Theme.of(context).colorScheme.primary.withOpacity(.14)),child:Icon(icon,color:_gold)),
      const SizedBox(width:12),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),
        Text(subtitle,style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.55),fontSize:10)),
      ])),
      Text(english?'Coming soon':'قريباً',style:const TextStyle(color:Color(0xFFFFB85C),fontSize:10,fontWeight:FontWeight.bold)),
    ]),
  );
}

class GlobalSearchScreen extends StatelessWidget {
  const GlobalSearchScreen({super.key,required this.english,required this.rooms,required this.onOpenChat,required this.onOpenRoom});
  final bool english;
  final List<Map<String,dynamic>> rooms;
  final Future<void> Function(Map<String,dynamic>) onOpenChat,onOpenRoom;
  String tr(String a,String b)=>english?b:a;
  @override Widget build(BuildContext context)=>Directionality(
    textDirection:english?TextDirection.ltr:TextDirection.rtl,
    child:DefaultTabController(length:2,child:Scaffold(
      appBar:AppBar(
        title:Text(tr('البحث','Search')),
        bottom:TabBar(tabs:[
          Tab(icon:const Icon(Icons.person_search_rounded),text:tr('الأعضاء بالـ ID','Members by ID')),
          Tab(icon:const Icon(Icons.meeting_room_rounded),text:tr('الرومات','Rooms')),
        ]),
      ),
      body:TabBarView(children:[
        MemberSearchPanel(english:english,onOpenChat:onOpenChat),
        _RoomSearchPanel(english:english,rooms:rooms,onOpenRoom:onOpenRoom),
      ]),
    )),
  );
}

class _RoomSearchPanel extends StatefulWidget {
  const _RoomSearchPanel({required this.english,required this.rooms,required this.onOpenRoom});
  final bool english;
  final List<Map<String,dynamic>> rooms;
  final Future<void> Function(Map<String,dynamic>) onOpenRoom;
  @override State<_RoomSearchPanel> createState()=>_RoomSearchPanelState();
}
class _RoomSearchPanelState extends State<_RoomSearchPanel>{
  final controller=TextEditingController();
  String query='';
  String tr(String a,String b)=>widget.english?b:a;
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final q=query.trim().toLowerCase();
    final results=widget.rooms.where((r)=>q.isEmpty||
      r['name'].toString().toLowerCase().contains(q)||
      r['id'].toString().toLowerCase().contains(q)).toList();
    return Column(children:[
      Padding(padding:const EdgeInsets.all(14),child:TextField(
        controller:controller,onChanged:(v)=>setState(()=>query=v),
        decoration:InputDecoration(prefixIcon:const Icon(Icons.search_rounded),hintText:tr('اسم الروم أو ID الروم','Room name or room ID')),
      )),
      Expanded(child:results.isEmpty?Center(child:Text(tr('ما لقينا رومات مطابقة.','No matching rooms found.'))):ListView.separated(
        padding:const EdgeInsets.fromLTRB(14,0,14,18),itemCount:results.length,separatorBuilder:(_,__)=>const SizedBox(height:8),
        itemBuilder:(context,index){
          final room=results[index];
          final cover=room['cover_url']?.toString();
          return Container(decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(16),border:Border.all(color:Theme.of(context).dividerColor.withOpacity(.4))),child:ListTile(
            leading:ClipRRect(borderRadius:BorderRadius.circular(10),child:cover!=null&&cover.isNotEmpty?Image.network(cover,width:48,height:48,fit:BoxFit.cover):Container(width:48,height:48,color:_purple.withOpacity(.18),child:const Icon(Icons.graphic_eq_rounded,color:_gold))),
            title:Text(room['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis),
            subtitle:Text('ID: ${room['id']}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:9,color:_muted)),
            trailing:IconButton(onPressed:()=>widget.onOpenRoom(room),icon:const Icon(Icons.arrow_forward_rounded,color:_gold)),
          ));
        },
      )),
    ]);
  }
}

class MemberSearchPanel extends StatefulWidget {
  const MemberSearchPanel({super.key,required this.english,required this.onOpenChat});
  final bool english;
  final Future<void> Function(Map<String,dynamic>) onOpenChat;
  @override State<MemberSearchPanel> createState()=>_MemberSearchPanelState();
}
class _MemberSearchPanelState extends State<MemberSearchPanel> {
  final controller=TextEditingController();
  Map<String,dynamic>? result;
  bool loading=false,searched=false,following=false,followLoading=false;
  int followerCount=0;
  String? error;
  String tr(String a,String b)=>widget.english?b:a;
  Future<void> search() async {
    final code=controller.text.trim();
    if(code.isEmpty){setState(()=>error=tr('اكتب ID العضو أولاً','Enter a member ID first'));return;}
    setState(() { loading=true; error=null; result=null; searched=false; });
    try {
      final row=await Supabase.instance.client.from('member_directory').select('user_id,user_code,display_name,avatar_url,country_iso,bio,support_level').eq('user_code',code).maybeSingle();
      if(mounted)setState(() { result=row==null?null:Map<String,dynamic>.from(row); searched=true; });
      if(row!=null){
        final memberId=row['user_id'] as String;
        final followed=await AppDataService.instance.isFollowingMember(memberId);
        final followers=await Supabase.instance.client.from('user_follows').select('follower_id').eq('followed_id',memberId);
        if(mounted)setState((){following=followed;followerCount=(followers as List).length;});
      }
    } catch(e) { if(mounted)setState(()=>error=e.toString()); }
    finally { if(mounted)setState(()=>loading=false); }
  }
  Future<void> toggleFollow()async{
    if(result==null||followLoading)return;
    setState(()=>followLoading=true);
    try{await AppDataService.instance.followMember(result!['user_id'].toString(),!following);final rows=await Supabase.instance.client.from('user_follows').select('follower_id').eq('followed_id',result!['user_id']);if(mounted)setState((){following=!following;followerCount=(rows as List).length;});}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>followLoading=false);}
  }
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,body:SafeArea(child:ListView(padding:const EdgeInsets.all(18),children:[
    Text(tr('ابحث عن شخص','Find someone'),style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900)),
    const SizedBox(height:6),Text(tr('اكتب رقم ID للوصول إلى الملف الشخصي','Enter a member ID to find their profile'),style:const TextStyle(color:_muted)),
    const SizedBox(height:20),
    Container(padding:const EdgeInsets.all(8),decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(20),border:Border.all(color:_purple.withOpacity(.35))),child:Row(children:[Expanded(child:TextField(controller:controller,textDirection:TextDirection.ltr,keyboardType:TextInputType.text,textCapitalization:TextCapitalization.characters,onSubmitted:(_)=>search(),decoration:InputDecoration(hintText:tr('أدخل ID هنا','Enter ID here'),border:InputBorder.none,filled:false,prefixIcon:const Icon(Icons.badge_outlined)))) ,const SizedBox(width:8),IconButton.filled(onPressed:loading?null:search,style:IconButton.styleFrom(backgroundColor:_purple),icon:loading?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.search))])),
    if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:const TextStyle(color:Colors.redAccent))),
    if(searched&&result==null)Padding(padding:const EdgeInsets.only(top:28),child:Column(children:[const Icon(Icons.person_search_rounded,size:56,color:_muted),const SizedBox(height:10),Text(tr('ما لكينا عضو بهذا الـ ID','No member found with this ID'),style:const TextStyle(color:_muted))])),
    if(result!=null)Container(margin:const EdgeInsets.only(top:22),padding:const EdgeInsets.all(18),decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),gradient:const LinearGradient(colors:[Color(0xFF49206D),Color(0xFF211039)]),border:Border.all(color:_purple.withOpacity(.45))),child:Column(children:[
      CircleAvatar(radius:43,backgroundColor:_purple.withOpacity(.25),backgroundImage:(result!['avatar_url'] as String?)?.isNotEmpty==true?NetworkImage(result!['avatar_url']):null,child:(result!['avatar_url'] as String?)?.isNotEmpty==true?null:const Icon(Icons.person,size:42,color:Colors.white)),
      const SizedBox(height:12),Text((result!['display_name']??'Member').toString(),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),const SizedBox(height:4),
      Text('ID: ${result!['user_code']}',textDirection:TextDirection.ltr,style:const TextStyle(color:_gold)),
      if((result!['bio']??'').toString().isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text(result!['bio'].toString(),textAlign:TextAlign.center,style:const TextStyle(color:_muted))),
      const SizedBox(height:12),
      Row(mainAxisAlignment:MainAxisAlignment.center,children:[const Icon(Icons.people_alt_outlined,color:_gold,size:17),const SizedBox(width:5),Text('$followerCount ${tr('متابع','followers')}',style:const TextStyle(color:_muted,fontSize:12))]),
      const SizedBox(height:14),
      Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:followLoading?null:toggleFollow,icon:Icon(following?Icons.person_remove_alt_1:Icons.person_add_alt_1),label:Text(following?tr('إلغاء المتابعة','Unfollow'):tr('متابعة','Follow')))),
        const SizedBox(width:8),
        Expanded(child:FilledButton.icon(onPressed:()=>widget.onOpenChat(result!),icon:const Icon(Icons.mark_email_unread_outlined),label:Text(tr('طلب مراسلة','Message request'))))
      ])
    ]))
  ]))));
}

class ChatScreen extends StatefulWidget{
  const ChatScreen({super.key,required this.conversationId,required this.person,required this.english});
  final String conversationId;final Map<String,dynamic> person;final bool english;
  @override State<ChatScreen> createState()=>_ChatScreenState();
}
class _ChatScreenState extends State<ChatScreen>{
  final data=AppDataService.instance;final input=TextEditingController();bool sending=false;
  String tr(String a,String b)=>widget.english?b:a;
  @override void dispose(){input.dispose();super.dispose();}
  Future<void> blockUser()async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('حظر هذا العضو؟','Block this member?')),content:Text(tr('لن يتمكن أي منكما من بدء مراسلة جديدة.','Neither of you will be able to start a new chat.')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حظر','Block')))]));
    if(ok==true){try{await data.blockMember(widget.person['user_id'].toString());if(mounted){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم حظر العضو.','Member blocked.'))));Navigator.pop(context);}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  }
  Future<void> reportUser()async{
    final c=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      backgroundColor:_panel,title:Text(tr('الإبلاغ عن العضو','Report member')),
      content:TextField(controller:c,maxLines:3,decoration:InputDecoration(hintText:tr('اكتب سبب البلاغ','Describe the issue'))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('إرسال','Submit')))],
    ));
    if(ok==true){
      if(c.text.trim().length<3){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('اكتب سبباً واضحاً للبلاغ.','Please provide a clear report reason.'))));
      }else{
        try{
          await Supabase.instance.client.from('user_reports').insert({'reporter_id':data.userId,'target_user_id':widget.person['user_id'],'reason':c.text.trim()});
          if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم إرسال البلاغ.','Report submitted.'))));
        }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
      }
    }
    c.dispose();
  }
  Future<void> send()async{
    final text=input.text.trim();
    if(text.isEmpty||sending)return;
    input.clear();
    setState(()=>sending=true);
    try{
      await data.sendMessage(widget.conversationId,text);
    }catch(e){
      if(mounted){
        input.text=text;
        input.selection=TextSelection.collapsed(offset:text.length);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر إرسال الرسالة. احتفظت بالنص حتى تعيد المحاولة.','Message failed to send. Your text has been restored so you can retry.'))));
      }
      debugPrint('Chat message send failed: $e');
    }finally{if(mounted)setState(()=>sending=false);}
  }
  @override Widget build(BuildContext context){
    final uid=Supabase.instance.client.auth.currentUser!.id;
    return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(backgroundColor:Theme.of(context).scaffoldBackgroundColor,title:Text((widget.person['display_name']??'Member').toString()),actions:[IconButton(onPressed:blockUser,tooltip:tr('حظر','Block'),icon:const Icon(Icons.block,color:_gold)),IconButton(onPressed:reportUser,tooltip:tr('إبلاغ','Report'),icon:const Icon(Icons.flag_outlined,color:_gold))]),body:Column(children:[
      Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(stream:data.messagesStream(widget.conversationId),builder:(context,snapshot){
        if(snapshot.hasError)return Center(child:Text(snapshot.error.toString()));
        if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
        final messages=snapshot.data!;
        if(messages.isEmpty)return Center(child:Text(tr('ابدأ المحادثة برسالة لطيفة.','Start the conversation with a friendly message.'),style:const TextStyle(color:_muted)));
        return ListView.builder(reverse:false,padding:const EdgeInsets.all(14),itemCount:messages.length,itemBuilder:(context,index){final m=messages[index];final mine=m['sender_id']==uid;return Align(alignment:mine?Alignment.centerRight:Alignment.centerLeft,child:Container(margin:const EdgeInsets.symmetric(vertical:4),padding:const EdgeInsets.all(12),constraints:const BoxConstraints(maxWidth:300),decoration:BoxDecoration(color:mine?_purple.withOpacity(.28):_panel,borderRadius:BorderRadius.circular(15)),child:Text(m['body']??'')));});
      })),
      SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[Expanded(child:TextField(controller:input,minLines:1,maxLines:4,decoration:InputDecoration(hintText:tr('اكتب رسالة...','Write a message...'),filled:true,fillColor:_panel,border:OutlineInputBorder(borderRadius:BorderRadius.circular(18),borderSide:BorderSide.none)))),const SizedBox(width:8),IconButton.filled(onPressed:sending?null:send,icon:const Icon(Icons.send),style:IconButton.styleFrom(backgroundColor:_purple))])))
    ])));
  }
}

class AdminScreen extends StatefulWidget{
 const AdminScreen({super.key,required this.english,required this.role});
 final bool english;final String role;
 @override State<AdminScreen> createState()=>_AdminScreenState();
}
class _AdminScreenState extends State<AdminScreen>{
 List<Map<String,dynamic>> members=[],reports=[],rooms=[],gifts=[],storeItems=[],restrictions=[],coinRequests=[],paymentMethods=[],auditLogs=[];bool loading=true;
 String tr(String a,String b)=>widget.english?b:a;
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  setState(()=>loading=true);
  try{
   final db=Supabase.instance.client;
   final rows=await db.rpc('admin_list_members');
   final r=await db.from('user_reports').select('id,reporter_id,target_user_id,reason,status,created_at').order('created_at',ascending:false).limit(100);
   final rs=await db.from('rooms').select('id,name,owner_id,status,mic_count').order('created_at',ascending:false).limit(100);
   final gs=await db.from('gifts').select('id,name,coin_price,is_active,is_seasonal,starts_at,ends_at,rarity,animation_key').order('sort_order');
   final si=await db.from('store_items').select('id,item_code,category,name,name_en,asset_key,coin_price,is_active,sort_order,description,description_en,rarity,animation_key,is_limited,starts_at,ends_at,stock_limit,stock_sold,campaign_key').order('sort_order');
   final bans=await db.from('user_restrictions').select('user_id,status,reason,expires_at');
   final cr=await db.from('coin_payment_requests').select('id,user_id,package_code,price_usd,coin_amount,proof_path,transfer_reference,status,review_note,created_at').order('created_at',ascending:false).limit(100);
   final pm=await db.from('coin_payment_methods').select('id,method_name,instructions,account_label,account_value,is_active,sort_order').order('sort_order');
   final al=await db.from('admin_audit_logs').select('id,actor_id,action_key,entity_type,entity_id,reason,before_data,after_data,created_at').order('created_at',ascending:false).limit(100);
   if(mounted)setState((){members=List<Map<String,dynamic>>.from(rows);reports=List<Map<String,dynamic>>.from(r);rooms=List<Map<String,dynamic>>.from(rs);gifts=List<Map<String,dynamic>>.from(gs);storeItems=List<Map<String,dynamic>>.from(si);restrictions=List<Map<String,dynamic>>.from(bans);coinRequests=List<Map<String,dynamic>>.from(cr);paymentMethods=List<Map<String,dynamic>>.from(pm);auditLogs=List<Map<String,dynamic>>.from(al);});
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  finally{if(mounted)setState(()=>loading=false);}
 }
 Future<void> editPaymentMethod([Map<String,dynamic>? method])async{
  final name=TextEditingController(text:method?['method_name']?.toString()??'');
  final label=TextEditingController(text:method?['account_label']?.toString()??'');
  final value=TextEditingController(text:method?['account_value']?.toString()??'');
  final instructions=TextEditingController(text:method?['instructions']?.toString()??'');
  var active=method?['is_active']==true;
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
   backgroundColor:_panel,title:Text(tr(method==null?'إضافة طريقة دفع':'تعديل طريقة الدفع',method==null?'Add payment method':'Edit payment method')),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:name,decoration:InputDecoration(labelText:tr('اسم الطريقة','Method name'))),
    TextField(controller:label,decoration:InputDecoration(labelText:tr('عنوان بيانات التحويل','Account label'))),
    TextField(controller:value,decoration:InputDecoration(labelText:tr('رقم الحساب / المحفظة','Account / wallet number'))),
    TextField(controller:instructions,maxLines:4,decoration:InputDecoration(labelText:tr('تعليمات التحويل','Transfer instructions'))),
    SwitchListTile(value:active,onChanged:(v)=>setDialogState(()=>active=v),title:Text(tr('إظهار للمستخدمين','Show to users'))),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حفظ','Save')))],
  )));
  if(ok==true){
   if(name.text.trim().length<2||value.text.trim().length<3||instructions.text.trim().length<5){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('أكمل اسم الطريقة وبيانات التحويل والتعليمات.','Complete the method name, transfer details and instructions.'))));
   }else{
    final Map<String,dynamic> payload={'method_name':name.text.trim(),'account_label':label.text.trim(),'account_value':value.text.trim(),'instructions':instructions.text.trim(),'is_active':active,'updated_at':DateTime.now().toUtc().toIso8601String()};
    try{if(method==null){payload['sort_order']=paymentMethods.length+1;await Supabase.instance.client.from('coin_payment_methods').insert(payload);}else{await Supabase.instance.client.from('coin_payment_methods').update(payload).eq('id',method['id']);}await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
   }
  }
  name.dispose();label.dispose();value.dispose();instructions.dispose();
 }
 Future<void> previewCoinProof(Map<String,dynamic> request)async{
  try{
   final url=await Supabase.instance.client.storage.from('coin-payment-proofs').createSignedUrl(request['proof_path'].toString(),300);
   if(!mounted)return;
   await showDialog<void>(context:context,builder:(ctx)=>Dialog(backgroundColor:_panel,child:Padding(padding:const EdgeInsets.all(12),child:Column(mainAxisSize:MainAxisSize.min,children:[
    Text(tr('إثبات الدفع','Payment proof'),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold)),
    const SizedBox(height:10),InteractiveViewer(child:Image.network(url,errorBuilder:(_,__,___)=>Text(tr('تعذر عرض الصورة.','Could not display image.'),style:const TextStyle(color:Colors.white70)))),
    TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close'))),
   ]))));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> reviewCoinRequest(Map<String,dynamic> request,bool approve)async{
  String note='';
  if(!approve){
   final controller=TextEditingController();
   final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('رفض طلب الشحن','Reject top-up request')),content:TextField(controller:controller,maxLines:3,decoration:InputDecoration(labelText:tr('سبب الرفض (إلزامي)','Rejection reason (required)'))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('تأكيد الرفض','Confirm rejection')))]));
   if(ok!=true||controller.text.trim().length<3){controller.dispose();return;}note=controller.text.trim();controller.dispose();
  }else{
   final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تأكيد إضافة العملات','Confirm coin credit')),content:Text(tr('سيتم إضافة ','This will credit ')+request['coin_amount'].toString()+tr(' عملة إلى محفظة العضو.',' coins to the member wallet.')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('رجوع','Back'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('موافقة وإضافة','Approve and credit')))]));
   if(ok!=true)return;
  }
  try{await Supabase.instance.client.rpc('review_coin_payment_request',params:{'p_request_id':request['id'],'p_approve':approve,'p_review_note':note});await load();if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(approve?tr('تمت الموافقة وإضافة العملات.','Approved and coins credited.'):tr('تم رفض الطلب.','Request rejected.'))));}
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> changeRole(Map<String,dynamic> m,String role)async{try{await Supabase.instance.client.rpc('set_member_role',params:{'p_user_id':m['user_id'],'p_role':role});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 Future<void> changeReport(Map<String,dynamic> r,String status)async{try{await Supabase.instance.client.from('user_reports').update({'status':status,'resolved_at':status=='resolved'||status=='dismissed'?DateTime.now().toUtc().toIso8601String():null}).eq('id',r['id']);await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 Future<void> changeRoom(Map<String,dynamic> room,String status)async{try{await Supabase.instance.client.from('rooms').update({'status':status}).eq('id',room['id']);await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 Future<void> deleteRoom(Map<String,dynamic> room)async{
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
   backgroundColor:_panel,title:Text(tr('حذف الغرفة؟','Delete room?')),
   content:Text(tr('سيتم حذف غرفة ','This will delete room ')+(room['name']??'').toString()+tr(' نهائياً.',' permanently.')),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:Colors.red),child:Text(tr('حذف','Delete')))],
  ));
  if(ok!=true)return;
  try{await Supabase.instance.client.from('rooms').delete().eq('id',room['id']);await load();}
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> addGift()async{
  final n=TextEditingController(),p=TextEditingController(),starts=TextEditingController(),ends=TextEditingController(),animation=TextEditingController();
  var seasonal=false;
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
   backgroundColor:_panel,title:Text(tr('إضافة هدية','Add gift')),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:n,decoration:InputDecoration(labelText:tr('اسم الهدية','Gift name'))),
    TextField(controller:p,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('السعر بالعملات','Price in coins'))),
    SwitchListTile(value:seasonal,onChanged:(v)=>setDialogState(()=>seasonal=v),title:Text(tr('هدية موسمية','Seasonal gift'))),
    TextField(controller:animation,decoration:InputDecoration(labelText:tr('مفتاح الحركة (اختياري)','Animation key (optional)'))),
    TextField(controller:starts,decoration:InputDecoration(labelText:tr('بداية العرض ISO (اختياري)','Campaign start ISO (optional)'))),
    TextField(controller:ends,decoration:InputDecoration(labelText:tr('نهاية العرض ISO (اختياري)','Campaign end ISO (optional)'))),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('إضافة','Add')))],
  )));
  if(ok==true){
   final name=n.text.trim();
   final price=int.tryParse(p.text.trim());
   final startRaw=starts.text.trim(),endRaw=ends.text.trim();
   final startAt=startRaw.isEmpty?null:DateTime.tryParse(startRaw),endAt=endRaw.isEmpty?null:DateTime.tryParse(endRaw);
   final invalid=startRaw.isNotEmpty&&startAt==null||endRaw.isNotEmpty&&endAt==null||startAt!=null&&endAt!=null&&!endAt.isAfter(startAt);
   if(name.length<2||price==null||price<=0||invalid){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تحقق من الاسم والسعر وتواريخ العرض.','Check the name, price and campaign dates.'))));
   }else{
    try{await Supabase.instance.client.from('gifts').insert({
     'name':name,'coin_price':price,'sort_order':gifts.length+1,'is_active':true,
     'is_seasonal':seasonal,'animation_key':animation.text.trim(),
     'starts_at':startAt?.toUtc().toIso8601String(),'ends_at':endAt?.toUtc().toIso8601String(),
    });await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
   }
  }
  n.dispose();p.dispose();starts.dispose();ends.dispose();animation.dispose();
 }
 Future<void> editGift(Map<String,dynamic> gift)async{
  final price=TextEditingController(text:gift['coin_price']?.toString()??'');
  final starts=TextEditingController(text:gift['starts_at']?.toString()??'');
  final ends=TextEditingController(text:gift['ends_at']?.toString()??'');
  final animation=TextEditingController(text:gift['animation_key']?.toString()??'');
  var active=gift['is_active']==true,seasonal=gift['is_seasonal']==true;
  var rarity=(gift['rarity']??'common').toString();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
   backgroundColor:_panel,title:Text(tr('إعداد الهدية','Gift settings')),
   content:Column(mainAxisSize:MainAxisSize.min,children:[
    Text((gift['name']??'').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
    TextField(controller:price,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('السعر بالعملات','Price in coins'))),
    DropdownButtonFormField<String>(value:rarity,decoration:InputDecoration(labelText:tr('الندرة','Rarity')),items:const [
     DropdownMenuItem(value:'common',child:Text('Common')),DropdownMenuItem(value:'rare',child:Text('Rare')),
     DropdownMenuItem(value:'epic',child:Text('Epic')),DropdownMenuItem(value:'legendary',child:Text('Legendary')),
     DropdownMenuItem(value:'mythic',child:Text('Mythic')),
    ],onChanged:(v)=>setDialogState(()=>rarity=v??'common')),
    SwitchListTile(value:seasonal,onChanged:(v)=>setDialogState(()=>seasonal=v),title:Text(tr('هدية موسمية','Seasonal gift'))),
    TextField(controller:animation,decoration:InputDecoration(labelText:tr('مفتاح الحركة','Animation key'))),
    TextField(controller:starts,decoration:InputDecoration(labelText:tr('بداية العرض ISO (اختياري)','Campaign start ISO (optional)'))),
    TextField(controller:ends,decoration:InputDecoration(labelText:tr('نهاية العرض ISO (اختياري)','Campaign end ISO (optional)'))),
    SwitchListTile(value:active,onChanged:(v)=>setDialogState(()=>active=v),title:Text(tr('إتاحة الهدية','Enable gift'))),
   ]),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حفظ','Save')))],
  )));
  if(ok==true){
   final amount=int.tryParse(price.text.trim());
   final startRaw=starts.text.trim(),endRaw=ends.text.trim();
   final startAt=startRaw.isEmpty?null:DateTime.tryParse(startRaw),endAt=endRaw.isEmpty?null:DateTime.tryParse(endRaw);
   final invalid=startRaw.isNotEmpty&&startAt==null||endRaw.isNotEmpty&&endAt==null||startAt!=null&&endAt!=null&&!endAt.isAfter(startAt);
   if(amount==null||amount<=0||invalid){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تحقق من السعر وتواريخ العرض.','Check the price and campaign dates.'))));
   }else{
    try{await Supabase.instance.client.from('gifts').update({
     'coin_price':amount,'is_active':active,'is_seasonal':seasonal,'rarity':rarity,
     'starts_at':startAt?.toUtc().toIso8601String(),'ends_at':endAt?.toUtc().toIso8601String(),
     'animation_key':animation.text.trim()
    }).eq('id',gift['id']);await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
   }
  }
  price.dispose();starts.dispose();ends.dispose();animation.dispose();
 }
 Future<void> toggleGift(Map<String,dynamic> g)async{
  try{await Supabase.instance.client.from('gifts').update({'is_active':!(g['is_active']==true)}).eq('id',g['id']);await load();}
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> editStoreItem(Map<String,dynamic> item)async{
  final price=TextEditingController(text:item['coin_price']?.toString()??'');
  final stock=TextEditingController(text:item['stock_limit']?.toString()??'');
  final starts=TextEditingController(text:item['starts_at']?.toString()??'');
  final ends=TextEditingController(text:item['ends_at']?.toString()??'');
  var active=item['is_active']==true, limited=item['is_limited']==true;
  var rarity=(item['rarity']??'common').toString();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
   backgroundColor:_panel,title:Text(tr('تسعير عنصر المتجر','Set store item price')),
   content:Column(mainAxisSize:MainAxisSize.min,children:[
    Text(widget.english?(item['name_en']??item['name']).toString():item['name'].toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
    TextField(controller:price,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('السعر بالعملات','Price in coins'),hintText:tr('اتركه فارغاً لإيقاف البيع','Leave blank to keep unavailable'))),
    DropdownButtonFormField<String>(value:rarity,decoration:InputDecoration(labelText:tr('درجة الندرة','Rarity')),items:const [
     DropdownMenuItem(value:'common',child:Text('Common')),DropdownMenuItem(value:'rare',child:Text('Rare')),
     DropdownMenuItem(value:'epic',child:Text('Epic')),DropdownMenuItem(value:'legendary',child:Text('Legendary')),
     DropdownMenuItem(value:'mythic',child:Text('Mythic')),
    ],onChanged:(v)=>setDialogState(()=>rarity=v??'common')),
    SwitchListTile(value:limited,onChanged:(v)=>setDialogState(()=>limited=v),title:Text(tr('عنصر محدود / موسمي','Limited / seasonal item'))),
    TextField(controller:stock,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('حد المخزون (اختياري)','Stock limit (optional)'),hintText:tr('فارغ = غير محدود','Blank = unlimited'))),
    TextField(controller:starts,decoration:InputDecoration(labelText:tr('بداية العرض ISO (اختياري)','Campaign start ISO (optional)'),hintText:'2026-12-20T00:00:00Z')),
    TextField(controller:ends,decoration:InputDecoration(labelText:tr('نهاية العرض ISO (اختياري)','Campaign end ISO (optional)'),hintText:'2027-01-01T00:00:00Z')),
    SwitchListTile(value:active,onChanged:(v)=>setDialogState(()=>active=v),title:Text(tr('إتاحة العنصر للبيع','Make item available'))),
   ]),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حفظ','Save')))],
  )));
  if(ok==true){
   final raw=price.text.trim();final parsed=raw.isEmpty?null:int.tryParse(raw);
   final stockRaw=stock.text.trim();final stockLimit=stockRaw.isEmpty?null:int.tryParse(stockRaw);
   final stockSold=(item['stock_sold'] as num?)?.toInt()??0;
   final startRaw=starts.text.trim(),endRaw=ends.text.trim();
   final startAt=startRaw.isEmpty?null:DateTime.tryParse(startRaw),endAt=endRaw.isEmpty?null:DateTime.tryParse(endRaw);
   final invalidWindow=startRaw.isNotEmpty&&startAt==null||endRaw.isNotEmpty&&endAt==null||startAt!=null&&endAt!=null&&!endAt.isAfter(startAt);
   if(raw.isNotEmpty&&(parsed==null||parsed<=0)||active&&(parsed==null||parsed<=0)||stockRaw.isNotEmpty&&(stockLimit==null||stockLimit<stockSold)||invalidWindow){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('السعر لازم يكون أكبر من صفر قبل تفعيل العنصر.','A price greater than zero is required before activation.'))));
   }else{
    try{await Supabase.instance.client.from('store_items').update({
     'coin_price':parsed,'is_active':active,'rarity':rarity,'is_limited':limited,
     'stock_limit':stockLimit,'starts_at':startAt?.toUtc().toIso8601String(),
     'ends_at':endAt?.toUtc().toIso8601String(),'updated_at':DateTime.now().toUtc().toIso8601String()
    }).eq('id',item['id']);await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
   }
  }
  price.dispose();stock.dispose();starts.dispose();ends.dispose();
 }
 Future<void> changeMemberCode(Map<String,dynamic> member)async{
  final code=TextEditingController(text:(member['user_code']??'').toString()),reason=TextEditingController();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تغيير ID العضو','Change member ID')),content:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:code,maxLength:8,keyboardType:TextInputType.number,textDirection:TextDirection.ltr,decoration:InputDecoration(labelText:tr('المعرّف الجديد (8 أرقام)','New ID (8 digits)'))),
   TextField(controller:reason,maxLines:2,maxLength:300,decoration:InputDecoration(labelText:tr('سبب التغيير (إلزامي)','Reason (required)'))),
  ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حفظ ID','Save ID')))]));
  if(ok==true){
   if(!RegExp(r'^[0-9]{8}
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تفعيل VIP لمدة 30 يوماً','Grant 30-day VIP')),content:Text(tr('سيتم تمديد اشتراك VIP للعضو 30 يوماً. لا توجد عملية دفع حقيقية حالياً.','This grants or extends the member VIP subscription by 30 days. No real payment is processed.')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('تفعيل','Activate')))]));
  if(ok==true){try{await Supabase.instance.client.rpc('admin_activate_vip_subscription',params:{'p_user_id':member['user_id']});if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تفعيل VIP لمدة 30 يوماً.','VIP activated for 30 days.'))));await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 }

 bool isBanned(Map<String,dynamic> m)=>restrictions.any((r)=>r['user_id']==m['user_id']&&r['status']=='banned'&&(r['expires_at']==null||DateTime.tryParse(r['expires_at'].toString())?.isAfter(DateTime.now().toUtc())==true));
 Future<void> toggleBan(Map<String,dynamic> m)async{
  final banned=isBanned(m);String reason='';
  if(!banned){final c=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('حظر العضو','Ban member')),content:TextField(controller:c,maxLines:3,decoration:InputDecoration(hintText:tr('سبب الحظر','Reason for ban'))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حظر','Ban')))]));if(ok!=true||c.text.trim().length<3){c.dispose();return;}reason=c.text.trim();c.dispose();}
  try{await Supabase.instance.client.rpc('set_user_ban',params:{'p_user_id':m['user_id'],'p_banned':!banned,'p_reason':banned?'Unbanned by administration':reason,'p_expires_at':null});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> adjustWallet(Map<String,dynamic> m,int sign)async{
  final amount=TextEditingController(),reason=TextEditingController();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(sign>0?tr('إضافة رصيد مجاني','Grant free wallet credit'):tr('خصم من الرصيد','Debit wallet')),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('المبلغ بالعملات','Amount in coins'))),TextField(controller:reason,maxLength:300,decoration:InputDecoration(labelText:tr('سبب العملية','Reason')))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('تأكيد','Confirm')))]));
  if(ok==true){try{
    final value=int.tryParse(amount.text.trim());
    if(value==null||value<=0)throw ArgumentError(tr('أدخل مبلغاً صحيحاً أكبر من صفر.','Enter a valid amount greater than zero.'));
    if(reason.text.trim().length<3)throw ArgumentError(tr('اكتب سبب العملية.','Enter a reason for this operation.'));
    if(sign>0){
      await Supabase.instance.client.rpc('admin_grant_wallet_credit',params:{'p_user_id':m['user_id'],'p_amount':value,'p_reason':reason.text.trim()});
    }else{
      await Supabase.instance.client.rpc('admin_adjust_wallet',params:{'p_user_id':m['user_id'],'p_amount_delta':-value,'p_reason':reason.text.trim()});
    }
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(sign>0?tr('تمت إضافة الرصيد واحتساب نقاط VIP.','Credit added and VIP points updated.'):tr('تم خصم الرصيد.','Wallet debited.'))));
    await load();
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  amount.dispose();reason.dispose();
 }
 @override
  Widget build(BuildContext context) {
    final canManage = widget.role == 'admin' || widget.role == 'super_admin';
    return Directionality(
      textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          title: Text(tr('لوحة الإدارة', 'Admin panel')),
          actions: [
            if (canManage) IconButton(onPressed: addGift, icon: const Icon(Icons.card_giftcard)),
            IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(14),
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)),
                    child: Text(tr('صلاحيتك: ', 'Your role: ') + widget.role,
                        style: const TextStyle(color: _gold, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 16),
                  if(widget.role=='super_admin') Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:_panel,borderRadius:BorderRadius.circular(16),border:Border.all(color:_gold.withOpacity(.45))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                   Text(tr('ملخص مركز الإدارة','Control center overview'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900,fontSize:16)),
                   const SizedBox(height:12),
                   Wrap(spacing:8,runSpacing:8,children:[
                    _adminMetric(tr('الأعضاء','Members'),members.length,Icons.people_alt_rounded),
                    _adminMetric(tr('الغرف','Rooms'),rooms.length,Icons.graphic_eq_rounded),
                    _adminMetric(tr('البلاغات','Reports'),reports.length,Icons.flag_rounded),
                    _adminMetric(tr('طلبات الشحن','Top-ups'),coinRequests.where((x)=>x['status']=='pending').length,Icons.account_balance_wallet_rounded),
                   ]),
                  ]),
                  const SizedBox(height:16),
                  Text(tr('إدارة الأعضاء', 'Member management'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...members.map((m) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((m['display_name'] ?? 'Member').toString()),
                          subtitle: Text('ID: ' + (m['user_code'] ?? '').toString() + ' • ' + (m['role'] ?? 'member').toString(),
                              style: const TextStyle(color: _muted)),
                          trailing: canManage
                              ? PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'change_code') {\n                                      changeMemberCode(m);\n                                    } else if (v == 'credit') {
                                      adjustWallet(m, 1);
                                    } else if (v == 'debit') {
                                      adjustWallet(m, -1);
                                    } else if (v == 'vip') {
                                      grantVip(m);
                                    } else if (v == 'ban' || v == 'unban') {
                                      toggleBan(m);
                                    } else {
                                      changeRole(m, v);
                                    }
                                  },
                                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                                    if (widget.role == 'super_admin') PopupMenuItem(value: 'change_code', child: Text(tr('تغيير ID العضو','Change member ID'))),\n                                    PopupMenuItem(value: 'member', child: Text(tr('عضو', 'Member'))),
                                    PopupMenuItem(value: 'support', child: Text(tr('دعم فني', 'Support'))),
                                    if (widget.role == 'super_admin')
                                      const PopupMenuItem(value: 'admin', child: Text('Admin')),
                                    if (widget.role == 'super_admin')
                                      PopupMenuItem(value: 'credit', child: Text(tr('إضافة رصيد', 'Credit wallet'))),
                                    if (widget.role == 'super_admin')
                                      PopupMenuItem(value: 'debit', child: Text(tr('خصم رصيد', 'Debit wallet'))),
                                    if (widget.role == 'super_admin')
                                      PopupMenuItem(value: 'vip', child: Text(tr('تفعيل VIP لمدة 30 يوماً', 'Grant VIP for 30 days'))),
                                    PopupMenuItem(
                                      value: isBanned(m) ? 'unban' : 'ban',
                                      child: Text(isBanned(m) ? tr('إلغاء الحظر', 'Unban') : tr('حظر العضو', 'Ban member')),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      )),
                  const SizedBox(height: 18),
                  Text(tr('إدارة الرومات', 'Room management'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...rooms.map((r) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((r['name'] ?? '').toString()),
                          subtitle: Text((r['status'] ?? '').toString() + ' • ' + (r['mic_count'] ?? 8).toString() + ' mics',
                              style: const TextStyle(color: _muted)),
                          trailing: canManage
                              ? PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'delete') {
                                      deleteRoom(r);
                                    } else {
                                      changeRoom(r, v);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(value: 'open', child: Text(tr('فتح الغرفة', 'Open room'))),
                                    PopupMenuItem(value: 'closed', child: Text(tr('إغلاق الغرفة', 'Close room'))),
                                    PopupMenuItem(value: 'suspended', child: Text(tr('تعليق الغرفة', 'Suspend room'))),
                                    PopupMenuItem(value: 'delete', child: Text(tr('حذف الغرفة', 'Delete room'))),
                                  ],
                                )
                              : null,
                        ),
                      )),
                  const SizedBox(height: 18),
                  Text(tr('كتالوج الهدايا', 'Gift catalog'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...gifts.map((g) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((g['name'] ?? '').toString()),
                          subtitle: Text((g['coin_price'] ?? 0).toString() + ' coins' +
                            (g['is_seasonal']==true ? ' • '+tr('موسمية','Seasonal') : '') +
                            ' • '+(g['rarity']??'common').toString(),
                            style: const TextStyle(color: _muted)),
                          trailing: canManage ? Row(mainAxisSize:MainAxisSize.min,children:[
                           IconButton(icon:const Icon(Icons.edit,color:_gold),onPressed:()=>editGift(g)),
                           Switch(value:g['is_active']==true,onChanged:(_)=>toggleGift(g)),
                          ]) : null,
                        ),
                      )),
                  const SizedBox(height: 18),
                  Text(tr('عناصر المتجر','Store items'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...storeItems.map((item) => Card(
                    color: _panel,
                    child: ListTile(
                      title: Text(widget.english?(item['name_en']??item['name']).toString():(item['name']??'').toString()),
                      subtitle: Text((item['category'] ?? '').toString() + ' • ' +
                        (item['coin_price'] == null ? tr('السعر غير محدد','Price not set') : item['coin_price'].toString() + ' coins') +
                        (item['is_active'] == true ? ' • ' + tr('متاح','Active') : ' • ' + tr('متوقف','Inactive')) +
                        ' • ' + (item['rarity']??'common').toString() +
                        (item['is_limited']==true ? ' • ' + tr('محدود','Limited') : '') +
                        (item['stock_limit']!=null ? ' • ' + tr('المخزون ','Stock ')+(item['stock_sold']??0).toString()+'/'+item['stock_limit'].toString() : ''),
                        style: const TextStyle(color: _muted)),
                      trailing: canManage ? IconButton(icon: const Icon(Icons.edit,color:_gold),onPressed:()=>editStoreItem(item)) : null,
                    ),
                  )),
                  const SizedBox(height: 18),
                  Text(tr('طرق الدفع لشحن العملات','Coin payment methods'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
                  if(canManage)Align(alignment:AlignmentDirectional.centerStart,child:FilledButton.icon(onPressed:()=>editPaymentMethod(),icon:const Icon(Icons.add),label:Text(tr('إضافة طريقة دفع','Add payment method')))),
                  ...paymentMethods.map((m)=>Card(color:_panel,child:ListTile(
                   title:Text((m['method_name']??'').toString()),
                   subtitle:Text((m['account_label']??'').toString()+' • '+(m['account_value']??'').toString()+' • '+(m['is_active']==true?tr('فعالة','Active'):tr('متوقفة','Inactive')),style:const TextStyle(color:_muted)),
                   trailing:canManage?IconButton(icon:const Icon(Icons.edit,color:_gold),onPressed:()=>editPaymentMethod(m)):null,
                  ))),
                  const SizedBox(height:18),
                  Text(tr('طلبات شحن العملات','Coin top-up requests'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
                  if(coinRequests.isEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(tr('لا توجد طلبات شحن.','No coin top-up requests.'))),
                  ...coinRequests.map((r)=>Card(color:_panel,child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                   Text('${r['coin_amount']} 💎 • \$${(r['price_usd'] as num).toStringAsFixed(2)} • ${r['package_code']}',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                   Text('UID: ${r['user_id']} • ${r['status']}',style:const TextStyle(color:_muted,fontSize:10)),
                   if((r['transfer_reference']??'').toString().isNotEmpty)Text(tr('رقم الحوالة: ','Transfer ref: ')+(r['transfer_reference']).toString(),style:const TextStyle(color:_muted,fontSize:11)),
                   Row(children:[
                    TextButton.icon(onPressed:()=>previewCoinProof(r),icon:const Icon(Icons.image_search,color:_gold),label:Text(tr('عرض الإثبات','View proof'))),
                    const Spacer(),
                    if(canManage&&r['status']=='pending')IconButton(onPressed:()=>reviewCoinRequest(r,false),icon:const Icon(Icons.close,color:Colors.redAccent),tooltip:tr('رفض','Reject')),
                    if(canManage&&r['status']=='pending')IconButton(onPressed:()=>reviewCoinRequest(r,true),icon:const Icon(Icons.check_circle,color:Colors.greenAccent),tooltip:tr('موافقة وإضافة العملات','Approve and credit')),
                   ]),
                   if((r['review_note']??'').toString().isNotEmpty)Text((r['review_note']).toString(),style:const TextStyle(color:_muted,fontSize:11)),
                  ])))),
                  const SizedBox(height:18),
                  Text(tr('سجل العمليات الإدارية','Administrative audit log'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),\n                  if(widget.role=='super_admin'&&auditLogs.isEmpty) Padding(padding:const EdgeInsets.all(12),child:Text(tr('لا توجد عمليات مسجلة بعد.','No recorded actions yet.'))),\n                  if(widget.role=='super_admin') ...auditLogs.map((a)=>Card(color:_panel,child:ListTile(leading:const Icon(Icons.history_rounded,color:_gold),title:Text((a['action_key']??'').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text('${a['entity_type']} • ${a['entity_id']??''}\\n${a['reason']??''}\\n${a['created_at']??''}',style:const TextStyle(color:_muted,fontSize:10)),isThreeLine:true))),\n                  const SizedBox(height:18),\n                  Text(tr('البلاغات', 'Reports'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  if (reports.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(tr('لا توجد بلاغات.', 'No reports.')),
                    ),
                  ...reports.map((r) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((r['reason'] ?? '').toString()),
                          subtitle: Text((r['status'] ?? 'open').toString(), style: const TextStyle(color: _muted)),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) => changeReport(r, v),
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'reviewing', child: Text(tr('قيد المراجعة', 'Reviewing'))),
                              PopupMenuItem(value: 'resolved', child: Text(tr('تم الحل', 'Resolved'))),
                              PopupMenuItem(value: 'dismissed', child: Text(tr('رفض البلاغ', 'Dismiss'))),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
      ),
    );
  }

}
  Widget _adminMetric(String label,int value,IconData icon)=>Container(
   width:MediaQuery.of(context).size.width>600?145:((MediaQuery.of(context).size.width-72)/2),
   padding:const EdgeInsets.all(11),
   decoration:BoxDecoration(color:_bg,borderRadius:BorderRadius.circular(13),border:Border.all(color:_gold.withOpacity(.2))),
   child:Row(children:[Icon(icon,color:_gold,size:19),const SizedBox(width:8),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(value.toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:18)),
    Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:_muted,fontSize:10)),
   ]))]),
  );
}

class NotificationsScreen extends StatefulWidget{
 const NotificationsScreen({super.key,required this.english});final bool english;
 @override State<NotificationsScreen> createState()=>_NotificationsScreenState();
}
class _NotificationsScreenState extends State<NotificationsScreen>{
 List<Map<String,dynamic>> rows=[];bool loading=true;final Set<String> _updating= <String>{};int _loadGeneration=0;
 String tr(String a,String b)=>widget.english?b:a;
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  final generation=++_loadGeneration;
  if(mounted)setState(()=>loading=true);
  try{
   final user=Supabase.instance.client.auth.currentUser;
   if(user==null)throw StateError('No active session');
   final r=await Supabase.instance.client.from('notifications').select('id,title,body,notification_type,is_read,created_at').eq('user_id',user.id).order('created_at',ascending:false).limit(100);
   if(mounted&&generation==_loadGeneration)setState(()=>rows=List<Map<String,dynamic>>.from(r));
  }catch(e){
   if(mounted&&generation==_loadGeneration)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحميل الإشعارات. تحقق من الاتصال وحاول مجدداً.','Could not load notifications. Check your connection and try again.'))));
   debugPrint('Notifications load failed: $e');
  }finally{if(mounted&&generation==_loadGeneration)setState(()=>loading=false);}
 }
 Future<void> markRead(Map<String,dynamic> n)async{
  final id=n['id']?.toString();if(id==null||id.isEmpty||n['is_read']==true||!_updating.add(id))return;
  try{
   await Supabase.instance.client.from('notifications').update({'is_read':true}).eq('id',id);
   if(mounted)setState(()=>n['is_read']=true);
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحديث الإشعار. حاول مرة أخرى.','Could not update notification. Please try again.'))));
   debugPrint('Mark notification read failed: $e');
  }finally{_updating.remove(id);}
 }
 @override Widget build(BuildContext context)=>Directionality(
  textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
  child:Scaffold(
   backgroundColor:const Color(0xFF090316),
   appBar:AppBar(
    backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,elevation:0,
    title:Text(tr('الإشعارات','Notifications'),style:const TextStyle(fontWeight:FontWeight.w900)),
    actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh_rounded,color:_gold))],
   ),
   body:Container(
    decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),Color(0xFF090316)],stops:[0,.42,1])),
    child:loading
      ?const Center(child:CircularProgressIndicator(color:_gold))
      :rows.isEmpty
        ?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
          Container(width:76,height:76,decoration:BoxDecoration(shape:BoxShape.circle,color:_purple.withOpacity(.16),border:Border.all(color:const Color(0x887C3AED)),boxShadow:[BoxShadow(color:_purple.withOpacity(.2),blurRadius:20)]),child:const Icon(Icons.notifications_none_rounded,size:36,color:_gold)),
          const SizedBox(height:12),
          Text(tr('لا توجد إشعارات حالياً.','No notifications yet.'),style:const TextStyle(color:Colors.white70)),
        ]))
        :ListView.separated(
          padding:const EdgeInsets.fromLTRB(14,14,14,24),itemCount:rows.length,separatorBuilder:(_,__)=>const SizedBox(height:9),
          itemBuilder:(context,index){
           final n=rows[index];final read=n['is_read']==true;final type=n['notification_type']?.toString();
           final icon=type=='gift'?Icons.card_giftcard_rounded:type=='follow'?Icons.person_add_alt_1_rounded:type=='message'?Icons.mark_chat_unread_rounded:Icons.notifications_active_rounded;
           final created=DateTime.tryParse(n['created_at']?.toString()??'')?.toLocal();
           final stamp=created==null?'': '${created.year}/${created.month.toString().padLeft(2,'0')}/${created.day.toString().padLeft(2,'0')}  ${created.hour.toString().padLeft(2,'0')}:${created.minute.toString().padLeft(2,'0')}';
           return Material(color:Colors.transparent,child:InkWell(
            borderRadius:BorderRadius.circular(18),onTap:()=>markRead(n),
            child:Container(
             padding:const EdgeInsets.all(13),
             decoration:BoxDecoration(
              gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:read?[const Color(0xD9170A2E),const Color(0xF20D061B)]:[const Color(0xF02B1252),const Color(0xF20D061B)]),
              borderRadius:BorderRadius.circular(18),
              border:Border.all(color:read?const Color(0x557C3AED):const Color(0xB8C084FC),width:read?1:1.2),
              boxShadow:[BoxShadow(color:_purple.withOpacity(read ? 0.10 : 0.20),blurRadius:14)],
             ),
             child:Row(children:[
              Container(width:46,height:46,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:const Color(0xFFF59E0B).withOpacity(.18),blurRadius:12)]),child:Icon(icon,color:const Color(0xFF24160A),size:22)),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
               Row(children:[
                Expanded(child:Text((n['title']??'').toString(),style:TextStyle(color:Colors.white,fontSize:13,fontWeight:read?FontWeight.w600:FontWeight.w900))),
                if(!read)Container(width:7,height:7,decoration:const BoxDecoration(shape:BoxShape.circle,color:_gold)),
               ]),
               const SizedBox(height:4),
               Text((n['body']??'').toString(),style:const TextStyle(color:Color(0xFFC8B9DF),fontSize:11),maxLines:3,overflow:TextOverflow.ellipsis),
               if(stamp.isNotEmpty)Padding(padding:const EdgeInsets.only(top:5),child:Text(stamp,style:const TextStyle(color:Color(0xFF9B86BC),fontSize:9))),
              ])),
             ]),
            ),
           ));
          },
         ),
   ),
  ),
 );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.english});
  final bool english;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final name = TextEditingController();
  final bio = TextEditingController();
  bool loading = true, saving = false, uploadingAvatar = false, uploadingCover = false;
  String? avatarUrl, coverUrl;

  String tr(String ar, String en) => widget.english ? en : ar;
  void notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      final row = await Supabase.instance.client.from('profiles')
        .select('display_name,bio,avatar_url,cover_url').eq('id', user.id).single();
      if (!mounted) return;
      name.text = (row['display_name'] ?? '').toString();
      bio.text = (row['bio'] ?? '').toString();
      setState(() {
        avatarUrl = row['avatar_url']?.toString();
        coverUrl = row['cover_url']?.toString();
      });
    } catch (e) {
      debugPrint('Profile editor load failed: $e');
      notice(tr('تعذر تحميل بيانات الملف الشخصي. حاول تحديث الصفحة.','Could not load profile details. Please try again.'));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> pickAvatar() async {
    if (uploadingAvatar || saving) return;
    setState(() => uploadingAvatar = true);
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('اختيار من المعرض','Choose from gallery')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          ListTile(leading: const Icon(Icons.photo_camera_outlined),
            title: Text(tr('التقاط صورة بالكاميرا','Take a photo')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        ])),
      );
      if (source == null || !mounted) return;
      final image = await ImagePicker().pickImage(source: source, imageQuality: 88, maxWidth: 1200);
      if (image == null || !mounted) return;
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      final path = user.id + '/avatar-' + DateTime.now().millisecondsSinceEpoch.toString() + '.jpg';
      await Supabase.instance.client.storage.from('avatars')
        .upload(path, File(image.path), fileOptions: const FileOptions(upsert: true));
      final url = Supabase.instance.client.storage.from('avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'avatar_url': url}).eq('id', user.id);
      if (mounted) {
        setState(() => avatarUrl = url);
        notice(tr('تم تحديث الصورة الشخصية.','Profile photo updated.'));
      }
    } catch (e) {
      debugPrint('Avatar upload failed: $e');
      notice(tr('تعذر رفع الصورة. تحقق من الاتصال وحاول مرة ثانية.','Could not upload the photo. Check your connection and try again.'));
    } finally {
      if (mounted) setState(() => uploadingAvatar = false);
    }
  }

  Future<void> pickCover() async {
    if (uploadingCover || saving) return;
    setState(() => uploadingCover = true);
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1800);
      if (image == null || !mounted) return;
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      final path = user.id + '/cover-' + DateTime.now().millisecondsSinceEpoch.toString() + '.jpg';
      await Supabase.instance.client.storage.from('covers')
        .upload(path, File(image.path), fileOptions: const FileOptions(upsert: true));
      final url = Supabase.instance.client.storage.from('covers').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'cover_url': url}).eq('id', user.id);
      if (mounted) {
        setState(() => coverUrl = url);
        notice(tr('تم تحديث غلاف الملف الشخصي.','Profile cover updated.'));
      }
    } catch (e) {
      debugPrint('Cover upload failed: $e');
      notice(tr('تعذر رفع الغلاف. تحقق من الاتصال وحاول مرة ثانية.','Could not upload the cover. Check your connection and try again.'));
    } finally {
      if (mounted) setState(() => uploadingCover = false);
    }
  }

  Future<void> save() async {
    final displayName = name.text.trim();
    if (displayName.length < 2 || displayName.length > 40) {
      notice(tr('الاسم لازم يكون بين حرفين و40 حرفاً.','Name must be between 2 and 40 characters.'));
      return;
    }
    if (bio.text.trim().length > 300 || saving || uploadingAvatar || uploadingCover) return;
    setState(() => saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      await Supabase.instance.client.from('profiles').update({
        'display_name': displayName,
        'bio': bio.text.trim(),
      }).eq('id', user.id);
      if (mounted) {
        notice(tr('تم حفظ الملف الشخصي.','Profile saved.'));
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('Profile save failed: $e');
      notice(tr('تعذر حفظ التغييرات. حاول مرة أخرى.','Could not save your changes. Please try again.'));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
    child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(tr('تعديل الملف الشخصي','Edit profile'))),
      body: loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(padding: const EdgeInsets.all(18), children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _gold.withOpacity(.55)),
              boxShadow: [BoxShadow(color: _purple.withOpacity(.12), blurRadius: 18)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Stack(children: [
                SizedBox(
                  height: 158, width: double.infinity,
                  child: coverUrl != null && coverUrl!.isNotEmpty
                    ? Image.network(coverUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _coverPlaceholder())
                    : _coverPlaceholder(),
                ),
                PositionedDirectional(end: 10, bottom: 10,
                  child: FilledButton.tonalIcon(
                    onPressed: uploadingCover || saving ? null : pickCover,
                    icon: uploadingCover
                      ? const SizedBox(width: 16,height: 16,child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wallpaper_rounded),
                    label: Text(tr('تغيير الغلاف','Change cover')),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          Center(child: Stack(children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _gold, width: 2),
                boxShadow: [BoxShadow(color: _purple.withOpacity(.22), blurRadius: 18)]),
              child: CircleAvatar(
                radius: 52,
                backgroundColor: _panel,
                backgroundImage: avatarUrl != null && avatarUrl!.isNotEmpty ? NetworkImage(avatarUrl!) : null,
                onBackgroundImageError: (_, __) {},
                child: avatarUrl == null || avatarUrl!.isEmpty
                  ? const Icon(Icons.person_rounded, size: 48, color: _gold) : null,
              ),
            ),
            Positioned(bottom: 0, right: 0, child: IconButton.filled(
              onPressed: uploadingAvatar || saving ? null : pickAvatar,
              icon: uploadingAvatar
                ? const SizedBox(width: 18,height: 18,child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.camera_alt_rounded),
            )),
          ])),
          const SizedBox(height: 22),
          TextField(controller: name, maxLength: 40, textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: tr('الاسم الظاهر','Display name'), prefixIcon: const Icon(Icons.badge_outlined))),
          const SizedBox(height: 14),
          TextField(controller: bio, maxLength: 300, maxLines: 4,
            decoration: InputDecoration(labelText: tr('السيرة الذاتية','Bio'), alignLabelWithHint: true, prefixIcon: const Icon(Icons.notes_rounded))),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: saving || uploadingAvatar || uploadingCover ? null : save,
            icon: saving ? const SizedBox(width: 18,height: 18,child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_rounded),
            label: Text(tr('حفظ التغييرات','Save changes')),
          ),
        ]),
    ),
  );

  Widget _coverPlaceholder() => Container(
    decoration: const BoxDecoration(gradient: LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF55217B), Color(0xFF15151D)],
    )),
    alignment: Alignment.center,
    child: const Icon(Icons.image_outlined, size: 42, color: Colors.white70),
  );
}

class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key, required this.english});
  final bool english;
  @override State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen> {
  bool loading = true, applying = false, walletUnavailable = false;
  int balance = 0, vipLevel = 1;
  String selected = 'frames';
  String profileFrame = 'default', roomBackground = 'aurora', micFrame = 'default';
  String? ownedRoomId, avatarUrl;
  Set<String> ownedAssetCodes = <String>{};
  List<Map<String,dynamic>> transactions = [], gifts = [];
  String tr(String a, String b) => widget.english ? b : a;

  static const _categories = <Map<String,String>>[
    {'id':'frames','ar':'إطارات الصور','en':'Avatar frames'},
    {'id':'badges','ar':'الشارات والمستويات','en':'Badges & levels'},
    {'id':'rooms','ar':'زخارف الغرف','en':'Room themes'},
    {'id':'posts','ar':'خلفيات المنشورات','en':'Post backgrounds'},
    {'id':'gifts','ar':'الهدايا','en':'Gifts'},
  ];

  static const List<Map<String,dynamic>> _visualAssets = [
    {'id':'royal_gold','category':'frames','name':'الإطار الملكي','en':'Royal Gold','desc':'إطار ذهبي حول صورتك الشخصية','enDesc':'A royal gold frame around your profile photo','applyType':'profile_frame','applyValue':'gold','icon':Icons.workspace_premium_rounded,'colors':[Color(0xFFFFE7A3),Color(0xFF8A5415),Color(0xFFFFD978)]},
    {'id':'amethyst','category':'frames','name':'إطار الجمشت','en':'Amethyst Frame','desc':'إطار بنفسجي مرصّع','enDesc':'A jeweled amethyst profile ring','applyType':'profile_frame','applyValue':'purple','icon':Icons.diamond_rounded,'colors':[Color(0xFFD8B8FF),Color(0xFF54258A),Color(0xFF9D6BDB)]},
    {'id':'ice_blue','category':'frames','name':'إطار الجليد','en':'Ice Blue','desc':'إطار فضي بلمعة زرقاء','enDesc':'Silver frame with an icy blue shine','applyType':'profile_frame','applyValue':'diamond','icon':Icons.ac_unit_rounded,'colors':[Color(0xFFE5F6FF),Color(0xFF286A9B),Color(0xFF8AD8FF)]},
    {'id':'vip_crown','category':'badges','name':'شارة التاج','en':'Crown Badge','desc':'تظهر الشارة وفق مستوى VIP الفعلي لحسابك','enDesc':'Your badge reflects your real VIP level','icon':Icons.workspace_premium_rounded,'colors':[Color(0xFFFFE7A3),Color(0xFF9A6419),Color(0xFFFFD978)]},
    {'id':'diamond_vip','category':'badges','name':'شارة الألماس','en':'Diamond VIP','desc':'شارة مستويات VIP، وليست تفعيل شراء','enDesc':'VIP level insignia, not a purchasable activation','icon':Icons.diamond_rounded,'colors':[Color(0xFFE8F5FF),Color(0xFF426A9C),Color(0xFF9CE5FF)]},
    {'id':'aurora','category':'rooms','name':'الشفق القطبي','en':'Aurora','desc':'خلفية هادئة متدرجة للغرفة','enDesc':'A calm aurora room background','applyType':'room_background','applyValue':'aurora','icon':Icons.wb_twilight_rounded,'colors':[Color(0xFF247B83),Color(0xFF172A53),Color(0xFF31134B)]},
    {'id':'mountains','category':'rooms','name':'الجبال','en':'Mountains','desc':'مشهد جبلي هادئ','enDesc':'A calm mountain landscape','applyType':'room_background','applyValue':'mountains','icon':Icons.landscape_rounded,'colors':[Color(0xFF78909C),Color(0xFF31434E),Color(0xFF18232C)]},
    {'id':'night_sky','category':'rooms','name':'سماء الليل','en':'Night Sky','desc':'سماء ليلية عميقة','enDesc':'A deep night sky','applyType':'room_background','applyValue':'night_sky','icon':Icons.nights_stay_rounded,'colors':[Color(0xFF40527B),Color(0xFF17213D),Color(0xFF090F20)]},
    {'id':'ocean','category':'rooms','name':'المحيط','en':'Ocean','desc':'درجات زرقاء بحرية','enDesc':'Ocean blue tones','applyType':'room_background','applyValue':'ocean','icon':Icons.waves_rounded,'colors':[Color(0xFF36A6C7),Color(0xFF14516D),Color(0xFF09263D)]},
    {'id':'forest','category':'rooms','name':'الغابة','en':'Forest','desc':'خلفية خضراء طبيعية','enDesc':'A natural forest background','applyType':'room_background','applyValue':'forest','icon':Icons.forest_rounded,'colors':[Color(0xFF5E8B65),Color(0xFF244B39),Color(0xFF102B25)]},
    {'id':'desert','category':'rooms','name':'الصحراء','en':'Desert','desc':'ألوان رملية دافئة','enDesc':'Warm desert colors','applyType':'room_background','applyValue':'desert','icon':Icons.wb_sunny_rounded,'colors':[Color(0xFFD4A66B),Color(0xFF80502D),Color(0xFF39251C)]},
    {'id':'city','category':'rooms','name':'المدينة','en':'City','desc':'أضواء المدينة ليلاً','enDesc':'City lights at night','applyType':'room_background','applyValue':'city','icon':Icons.location_city_rounded,'colors':[Color(0xFF7E79A7),Color(0xFF34304D),Color(0xFF151322)]},
    {'id':'purple','category':'rooms','name':'ليلة بنفسجية','en':'Purple Night','desc':'خلفية ملكية بنفسجية','enDesc':'A royal purple backdrop','applyType':'room_background','applyValue':'purple','icon':Icons.nightlight_round,'colors':[Color(0xFF7139A6),Color(0xFF1A0C32),Color(0xFF090316)]},
    {'id':'lake','category':'rooms','name':'البحيرة','en':'Lake','desc':'انعكاسات مائية هادئة','enDesc':'Quiet water reflections','applyType':'room_background','applyValue':'lake','icon':Icons.water_rounded,'colors':[Color(0xFF7DA9A8),Color(0xFF355B66),Color(0xFF172E3C)]},
    {'id':'galaxy','category':'rooms','name':'المجرة','en':'Galaxy','desc':'مشهد فضائي عميق','enDesc':'A deep galaxy scene','applyType':'room_background','applyValue':'galaxy','icon':Icons.auto_awesome_rounded,'colors':[Color(0xFF7753B8),Color(0xFF2C1D5C),Color(0xFF0D0A24)]},
    {'id':'mic_gold','category':'rooms','name':'إطار مايك ذهبي','en':'Gold Mic Frame','desc':'إطار ذهبي لمقاعد المايك في غرفتك','enDesc':'Gold microphone-seat frame for your room','applyType':'mic_frame','applyValue':'gold','icon':Icons.mic_rounded,'colors':[Color(0xFFFFE7A3),Color(0xFF8A5415),Color(0xFFFFD978)]},
    {'id':'mic_purple','category':'rooms','name':'إطار مايك بنفسجي','en':'Purple Mic Frame','desc':'إطار بنفسجي لمقاعد المايك في غرفتك','enDesc':'Purple microphone-seat frame for your room','applyType':'mic_frame','applyValue':'purple','icon':Icons.mic_rounded,'colors':[Color(0xFFD8B8FF),Color(0xFF54258A),Color(0xFF9D6BDB)]},
    {'id':'mic_diamond','category':'rooms','name':'إطار مايك ألماسي','en':'Diamond Mic Frame','desc':'إطار ألماسي لمقاعد المايك في غرفتك','enDesc':'Diamond microphone-seat frame for your room','applyType':'mic_frame','applyValue':'diamond','icon':Icons.diamond_rounded,'colors':[Color(0xFFE5F6FF),Color(0xFF286A9B),Color(0xFF8AD8FF)]},
    {'id':'gold_post','category':'posts','name':'لمسة ذهبية','en':'Golden Touch','desc':'خلفية ذهبية أنيقة لمنشورك القادم','enDesc':'An elegant gold background for your next post','applyType':'post_background','applyValue':'gold_post','icon':Icons.auto_awesome_rounded,'colors':[Color(0xFF8B672A),Color(0xFF2D1B27),Color(0xFF100B1C)]},
    {'id':'purple_post','category':'posts','name':'ليلكي','en':'Lilac','desc':'خلفية بنفسجية ناعمة لمنشورك القادم','enDesc':'A soft lilac background for your next post','applyType':'post_background','applyValue':'purple_post','icon':Icons.palette_rounded,'colors':[Color(0xFF9867C5),Color(0xFF42245F),Color(0xFF160D26)]},
  ];

  @override void initState() { super.initState(); load(); }

  Future<void> load() async {
    if (mounted) setState(() => loading = true);
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    var nextBalance = 0, nextVip = 1;
    var nextFrame = 'default', nextBackground = 'aurora', nextMicFrame = 'default';
    String? nextRoomId, nextAvatarUrl;
    var nextWalletUnavailable = false;
    var nextTransactions = <Map<String,dynamic>>[];
    var nextGifts = <Map<String,dynamic>>[];
    var nextOwnedAssetCodes = <String>{};
    if (uid != null) {
      try {
        final p = await db.from('profiles').select('profile_frame,vip_level,avatar_url').eq('id', uid).single();
        nextFrame = (p['profile_frame'] ?? 'default').toString();
        nextVip = (p['vip_level'] as num?)?.toInt() ?? 1;
        nextAvatarUrl = p['avatar_url']?.toString();
      } catch (e) { debugPrint('Asset profile load: $e'); }
      try {
        final room = await db.from('rooms').select('id,background_key,mic_frame').eq('owner_id', uid).maybeSingle();
        if (room != null) {
          nextRoomId = room['id']?.toString();
          nextBackground = (room['background_key'] ?? 'aurora').toString();
          nextMicFrame = (room['mic_frame'] ?? 'default').toString();
        }
      } catch (e) { debugPrint('Asset room load: $e'); }
      try {
        final w = await db.from('wallet_accounts').select('balance').eq('user_id', uid).maybeSingle();
        nextBalance = (w?['balance'] as num?)?.toInt() ?? 0;
      } catch (e) { nextWalletUnavailable = true; debugPrint('Asset wallet load: $e'); }
      try {
        final rows = await db.from('wallet_transactions').select('amount,transaction_type,description,created_at').eq('user_id', uid).order('created_at', ascending: false).limit(30);
        nextTransactions = List<Map<String,dynamic>>.from(rows);
      } catch (e) { debugPrint('Asset transactions load: $e'); }
      try {
        final inventoryRows = await db.from('user_inventory').select('item_id').eq('user_id', uid);
        final itemIds = List<Map<String,dynamic>>.from(inventoryRows).map((row)=>row['item_id'].toString()).toList();
        if (itemIds.isNotEmpty) {
          final items = await db.from('store_items').select('item_code').inFilter('id', itemIds);
          nextOwnedAssetCodes = List<Map<String,dynamic>>.from(items).map((row)=>row['item_code'].toString()).toSet();
        }
      } catch (e) { debugPrint('Asset inventory load: $e'); }

    }
    try {
      final rows = await db.from('gifts').select('id,name,coin_price,image_url').eq('is_active', true).order('sort_order');
      nextGifts = List<Map<String,dynamic>>.from(rows);
    } catch (e) { debugPrint('Asset gifts load: $e'); }
    if (!mounted) return;
    setState(() {
      balance = nextBalance; vipLevel = nextVip; profileFrame = nextFrame;
      roomBackground = nextBackground; micFrame = nextMicFrame; ownedRoomId = nextRoomId; avatarUrl = nextAvatarUrl;
      walletUnavailable = nextWalletUnavailable; transactions = nextTransactions; gifts = nextGifts; ownedAssetCodes = nextOwnedAssetCodes;
      loading = false;
    });
  }

  List<Map<String,dynamic>> get visibleAssets {
    if (selected == 'gifts') {
      return gifts.map((g) => <String,dynamic>{
        'id':g['id'], 'category':'gifts', 'name':g['name'], 'en':g['name'],
        'desc':tr('هدية من كتالوج Alfredo','Gift from the Alfredo catalog'),
        'enDesc':'Gift from the Alfredo catalog', 'icon':Icons.card_giftcard_rounded, 'imageUrl':g['image_url'],
        'colors':[const Color(0xFFFFD978),const Color(0xFF7A3F8C),const Color(0xFF32105F)],
        'price':g['coin_price'],
      }).toList();
    }
    return _visualAssets.where((a) => a['category'] == selected).toList();
  }

  bool isOwned(Map<String,dynamic> asset) => ownedAssetCodes.contains(asset['id']?.toString());
  bool isActive(Map<String,dynamic> asset) {
    final type = asset['applyType']?.toString(), value = asset['applyValue']?.toString();
    if (type == 'profile_frame') return profileFrame == value;
    if (type == 'room_background') return roomBackground == value;
    if (type == 'mic_frame') return micFrame == value;
    return false;
  }

  Future<void> applyAsset(Map<String,dynamic> asset, BuildContext sheetContext) async {
    final type = asset['applyType']?.toString();
    final value = asset['applyValue']?.toString();
    if (type == null || value == null) return;
    if (!isOwned(asset) && !isActive(asset)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('هذا العنصر غير مملوك. اشتره من المتجر أولاً.','You do not own this item yet. Purchase it from the store first.'))));
      return;
    }
    if (type == 'post_background') {
      Navigator.pop(sheetContext);
      await Navigator.push(context, MaterialPageRoute(builder: (_) => CreatePostScreen(english: widget.english, initialBackground: value)));
      return;
    }
    if ((type == 'room_background' || type == 'mic_frame') && ownedRoomId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('لازم تكون مالك غرفة حتى تطبق هذا العنصر.','You need to own a room to apply this item.'))));
      return;
    }
    if (applying) return;
    setState(() => applying = true);
    try {
      final db = Supabase.instance.client;
      final uid = db.auth.currentUser!.id;
      if (type == 'profile_frame') {
        await db.from('profiles').update({'profile_frame': value}).eq('id', uid);
        if (mounted) setState(() => profileFrame = value);
      } else if (type == 'room_background') {
        await db.from('rooms').update({'background_key': value}).eq('id', ownedRoomId!).eq('owner_id', uid);
        if (mounted) setState(() => roomBackground = value);
      } else if (type == 'mic_frame') {
        await db.from('rooms').update({'mic_frame': value}).eq('id', ownedRoomId!).eq('owner_id', uid);
        if (mounted) setState(() => micFrame = value);
      }
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم تطبيق العنصر وحفظه.','Item applied and saved.'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تعذر تطبيق العنصر: ', 'Could not apply item: ') + e.toString())));
    } finally {
      if (mounted) setState(() => applying = false);
    }
  }

  void previewAsset(Map<String,dynamic> asset) {
    final colors = (asset['colors'] as List).cast<Color>();
    final type = asset['applyType']?.toString();
    final canApply = type != null && (isOwned(asset) || isActive(asset)) && (type == 'profile_frame' || type == 'post_background' || ownedRoomId != null);
    showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20,20,20,26),
          decoration: const BoxDecoration(color: Color(0xFF170A2E), borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width:46,height:4,decoration:BoxDecoration(color:Colors.white24,borderRadius:BorderRadius.circular(8))),
            const SizedBox(height:18),
            Container(width:116,height:116,decoration:BoxDecoration(
              shape:BoxShape.circle,gradient:LinearGradient(colors:colors,begin:Alignment.topLeft,end:Alignment.bottomRight),
              border:Border.all(color:_gold,width:2),boxShadow:[BoxShadow(color:colors.first.withOpacity(.35),blurRadius:24)],
            ),child:asset['imageUrl']!=null&&asset['imageUrl'].toString().isNotEmpty
              ?ClipOval(child:Image.network(asset['imageUrl'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(asset['icon'] as IconData,color:Colors.white,size:52)))
              :asset['category']=='frames'
                ?RoyalAvatarFrame(size:92,showCrown:false,accent:colors.first,child:CircleAvatar(backgroundColor:const Color(0xFF34204A),backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?const Icon(Icons.person,color:Colors.white,size:38):null))
                :Icon(asset['icon'] as IconData,color:Colors.white,size:52)),
            const SizedBox(height:15),
            Text(widget.english ? asset['en'].toString() : asset['name'].toString(),style:const TextStyle(color:_gold,fontSize:19,fontWeight:FontWeight.w900)),
            const SizedBox(height:7),
            Text(widget.english ? asset['enDesc'].toString() : asset['desc'].toString(),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70)),
            if(asset['price']!=null) Padding(padding:const EdgeInsets.only(top:10),child:Text(asset['price'].toString()+' '+tr('عملة','coins'),style:const TextStyle(color:_gold,fontWeight:FontWeight.bold))),
            if(asset['category']=='badges') Padding(padding:const EdgeInsets.only(top:10),child:Text('VIP ' + vipLevel.toString(),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900))),
            if(type!=null && !isOwned(asset) && !isActive(asset)) Padding(padding:const EdgeInsets.only(top:10),child:Text(tr('هذا العنصر غير مملوك. اشتره من المتجر أولاً.','This item is not owned. Purchase it from the store first.'),style:const TextStyle(color:Colors.orangeAccent,fontSize:11))),
            if(type=='room_background' && ownedRoomId==null) Padding(padding:const EdgeInsets.only(top:10),child:Text(tr('تحتاج إلى امتلاك غرفة لتطبيق الخلفية.','You need to own a room to apply this background.'),style:const TextStyle(color:Colors.white54,fontSize:11))),
            const SizedBox(height:16),
            if (canApply) SizedBox(width:double.infinity,child:FilledButton.icon(
              onPressed: applying ? null : () => applyAsset(asset, ctx),
              icon: Icon(isActive(asset)?Icons.check_circle:Icons.auto_awesome_rounded),
              label: Text(isActive(asset)?tr('مُطبق حالياً','Currently applied'):type=='post_background'?tr('استخدمها بمنشور','Use in a post'):tr('تطبيق وحفظ','Apply and save')),
              style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24123B)),
            )),
            if (!canApply) Text(tr('هذه معاينة فقط. الشارات تعتمد على مستوى VIP الحقيقي، والهدايا تُرسل من داخل الغرفة.','Preview only. Badges follow your real VIP level, and gifts are sent from inside a room.'),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white54,fontSize:11,height:1.5)),
            const SizedBox(height:8),
            OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق المعاينة','Close preview'))),
          ]),
        ),
      ),
    );
  }

  Widget assetCard(Map<String,dynamic> asset) {
    final colors = (asset['colors'] as List).cast<Color>();
    final active = isActive(asset);
    return InkWell(
      onTap:()=>previewAsset(asset),borderRadius:BorderRadius.circular(18),
      child:Container(
        padding:const EdgeInsets.all(11),
        decoration:BoxDecoration(color:const Color(0xFF1A0D2D),borderRadius:BorderRadius.circular(18),border:Border.all(color:active?_gold:_gold.withOpacity(.22),width:active?1.7:1)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Container(width:double.infinity,decoration:BoxDecoration(
            borderRadius:BorderRadius.circular(13),gradient:LinearGradient(colors:colors,begin:Alignment.topLeft,end:Alignment.bottomRight),
          ),child:Stack(children:[
            PositionedDirectional(top:8,end:8,child:Icon(active?Icons.check_circle:Icons.auto_awesome_rounded,color:Colors.white.withOpacity(.8),size:17)),
            Center(child:asset['imageUrl']!=null&&asset['imageUrl'].toString().isNotEmpty
              ?ClipRRect(borderRadius:BorderRadius.circular(13),child:Image.network(asset['imageUrl'].toString(),width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(asset['icon'] as IconData,color:Colors.white,size:37)))
              :asset['category']=='frames'
                ?RoyalAvatarFrame(size:58,showCrown:false,accent:colors.first,child:CircleAvatar(backgroundColor:const Color(0xFF34204A),backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?const Icon(Icons.person,color:Colors.white,size:25):null))
                :Icon(asset['icon'] as IconData,color:Colors.white,size:37)),
          ]))),
          const SizedBox(height:9),
          Text(widget.english?asset['en'].toString():asset['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:11)),
          const SizedBox(height:4),
          Row(children:[
            Expanded(child:Text(active?tr('مُطبق','Applied'):asset['price']!=null?asset['price'].toString()+' 💎':asset['applyType']!=null?(isOwned(asset)?tr('مملوك','Owned'):tr('مغلق','Locked')):tr('معاينة','Preview'),style:TextStyle(color:active?_gold:isOwned(asset)?Colors.greenAccent:Colors.white70,fontSize:10,fontWeight:FontWeight.bold))),
            const Icon(Icons.visibility_outlined,color:_gold,size:15),
          ]),
        ]),
      ),
    );
  }

  @override Widget build(BuildContext context) => Directionality(
    textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
    child:Scaffold(
      backgroundColor:const Color(0xFF090316),
      appBar:AppBar(backgroundColor:const Color(0xFF170A2E),title:Text(tr('مكتبة ممتلكاتي','My Asset Library')),actions:[IconButton(onPressed:loading?null:load,icon:const Icon(Icons.refresh_rounded))]),
      body:loading?const Center(child:CircularProgressIndicator(color:_gold)):ListView(padding:const EdgeInsets.all(16),children:[
        Container(
          padding:const EdgeInsets.all(18),
          decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF60458F),Color(0xFF202A49),Color(0xFF170A2E)]),border:Border.all(color:_gold.withOpacity(.45))),
          child:Row(children:[
            const Icon(Icons.diamond_rounded,color:_gold,size:34),const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(tr('رصيد العملات','Coin balance'),style:const TextStyle(color:Colors.white70,fontSize:11)),
              const SizedBox(height:4),Text(walletUnavailable?tr('غير متاح حالياً','Unavailable'):balance.toString(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w900,color:_gold)),
            ])),
            FilledButton.icon(
              onPressed:()=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('الرصيد يضيفه الأدمن حالياً. الدفع الحقيقي مؤجل.','The admin currently grants wallet credit. Real payments are deferred.')))),
              icon:const Icon(Icons.add_card_rounded,size:17),label:Text(tr('شحن','Top up')),
              style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24123B)),
            ),
          ]),
        ),
        const SizedBox(height:20),
        Text(tr('استكشف مكتبة Alfredo','Explore the Alfredo library'),style:const TextStyle(color:_gold,fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:5),
        Text(tr('طبّق إطار ملفك، وخلفية غرفتك وإطار المايك، أو اختر خلفية لمنشورك القادم.','Apply your profile frame, room background and mic frame, or choose a background for your next post.'),style:const TextStyle(color:Colors.white60,fontSize:11,height:1.5)),
        const SizedBox(height:14),
        SizedBox(height:40,child:ListView(scrollDirection:Axis.horizontal,children:_categories.map((cat)=>Padding(
          padding:const EdgeInsetsDirectional.only(end:7),
          child:ChoiceChip(
            label:Text(widget.english?cat['en']!:cat['ar']!),selected:selected==cat['id'],
            onSelected:(_)=>setState(()=>selected=cat['id']!),
            selectedColor:_gold,backgroundColor:const Color(0xFF24123B),
            labelStyle:TextStyle(color:selected==cat['id']?const Color(0xFF24123B):Colors.white70,fontSize:10,fontWeight:FontWeight.bold),
            side:BorderSide(color:selected==cat['id']?_gold:Colors.white24),
          ),
        )).toList())),
        const SizedBox(height:13),
        if(visibleAssets.isEmpty)Padding(padding:const EdgeInsets.all(24),child:Center(child:Text(tr('ماكو عناصر بهذا القسم حالياً.','No items in this category yet.'),style:const TextStyle(color:Colors.white60))))
        else GridView.builder(
          shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:visibleAssets.length,
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,mainAxisSpacing:11,crossAxisSpacing:11,childAspectRatio:.88),
          itemBuilder:(context,index)=>assetCard(visibleAssets[index]),
        ),
        const SizedBox(height:22),
        Text(tr('سجل العمليات','Transaction history'),style:const TextStyle(color:_gold,fontSize:17,fontWeight:FontWeight.w900)),
        if(transactions.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(tr('لا توجد عمليات مسجلة حالياً.','No transactions recorded yet.'),style:const TextStyle(color:Colors.white54)))
        else ...transactions.map((t){
          final amount=(t['amount'] as num?)??0;
          return ListTile(
            contentPadding:EdgeInsets.zero,
            leading:Icon(amount>0?Icons.south_west_rounded:Icons.north_east_rounded,color:amount>0?Colors.greenAccent:AlfredoTokens.errorDark),
            title:Text((t['description']??t['transaction_type']??'').toString(),style:const TextStyle(color:Colors.white,fontSize:12)),
            trailing:Text((amount>0?'+':'')+amount.toString(),style:const TextStyle(color:_gold,fontWeight:FontWeight.bold)),
          );
        }),
      ]),
    ),
  );
}

class SettingsScreen extends StatefulWidget{
 const SettingsScreen({super.key,required this.english});final bool english;
 @override State<SettingsScreen> createState()=>_SettingsScreenState();
}
class _SettingsScreenState extends State<SettingsScreen>{
 String theme='dark';bool english=false,saving=false,notifications=true,sounds=true,showOnline=true,privateProfile=false;
 String tr(String a,String b)=>english?b:a;
 @override void initState(){super.initState();english=widget.english;load();}
 Future<void> load()async{try{final p=await Supabase.instance.client.from('profiles').select('theme_mode,app_language,notifications_enabled,sound_effects_enabled,show_online_status,private_profile').eq('id',Supabase.instance.client.auth.currentUser!.id).single();if(mounted)setState((){theme=p['theme_mode']??'dark';english=p['app_language']=='en';notifications=p['notifications_enabled']!=false;sounds=p['sound_effects_enabled']!=false;showOnline=p['show_online_status']!=false;privateProfile=p['private_profile']==true;});}catch(_){}}
 Future<void> save()async{setState(()=>saving=true);try{await AppDataService.instance.updatePreferences(theme:theme,language:english?'en':'ar');await Supabase.instance.client.from('profiles').update({'notifications_enabled':notifications,'sound_effects_enabled':sounds,'show_online_status':showOnline,'private_profile':privateProfile}).eq('id',Supabase.instance.client.auth.currentUser!.id);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;if(mounted)Navigator.pop(context,english);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>saving=false);}}
 @override Widget build(BuildContext context)=>Directionality(textDirection:english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('الإعدادات','Settings'))),body:ListView(padding:const EdgeInsets.all(18),children:[Text(tr('المظهر','Appearance'),style:const TextStyle(fontWeight:FontWeight.bold)),RadioListTile<String>(value:'dark',groupValue:theme,title:Text(tr('الوضع الداكن','Dark mode')),onChanged:(v){setState(()=>theme=v!);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;}),RadioListTile<String>(value:'light',groupValue:theme,title:Text(tr('الوضع الفاتح','Light mode')),onChanged:(v){setState(()=>theme=v!);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;}),RadioListTile<String>(value:'system',groupValue:theme,title:Text(tr('حسب الجهاز','System default')),onChanged:(v){setState(()=>theme=v!);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;}),const Divider(),Text(tr('اللغة','Language'),style:const TextStyle(fontWeight:FontWeight.bold)),SwitchListTile(value:english,onChanged:(v)=>setState(()=>english=v),title:Text(english?'English':'العربية')),const Divider(),Text(tr('الخصوصية والإشعارات','Privacy and notifications'),style:const TextStyle(fontWeight:FontWeight.bold)),SwitchListTile(value:notifications,onChanged:(v)=>setState(()=>notifications=v),title:Text(tr('الإشعارات','Notifications'))),SwitchListTile(value:sounds,onChanged:(v)=>setState(()=>sounds=v),title:Text(tr('المؤثرات الصوتية','Sound effects'))),SwitchListTile(value:showOnline,onChanged:(v)=>setState(()=>showOnline=v),title:Text(tr('إظهار حالة الاتصال','Show online status'))),SwitchListTile(value:privateProfile,onChanged:(v)=>setState(()=>privateProfile=v),title:Text(tr('حساب خاص','Private profile'))),FilledButton(onPressed:saving?null:save,child:Text(tr('حفظ الإعدادات','Save settings')))])));
}

class StoreScreen extends StatefulWidget {
 const StoreScreen({super.key,required this.english});
 final bool english;
 @override State<StoreScreen> createState()=>_StoreScreenState();
}
class _StoreScreenState extends State<StoreScreen>{
 List<Map<String,dynamic>> gifts=[],storeItems=[],coinPackages=[],paymentMethods=[],paymentRequests=[];
 bool loading=true,buying=false,walletUnavailable=false,submittingPayment=false;
 int walletBalance=0;
 Set<String> ownedItemIds=<String>{};
 Map<String,String> equippedSlots=<String,String>{};
 String query='';
 String category='all';
 String tr(String a,String b)=>widget.english?b:a;
 static const _storeCategories=<Map<String,String>>[
  {'id':'all','ar':'الكل','en':'All'},
  {'id':'profile_frame','ar':'إطارات الصور','en':'Profile frames'},
  {'id':'room_background','ar':'خلفيات الغرف','en':'Room backgrounds'},
  {'id':'mic_frame','ar':'إطارات المايك','en':'Mic frames'},
  {'id':'post_background','ar':'خلفيات المنشورات','en':'Post backgrounds'},
  {'id':'animated_profile_frame','ar':'إطارات متحركة','en':'Animated frames'},
  {'id':'entrance_effect','ar':'الدخوليات الأسطورية','en':'Legendary entrances'},
  {'id':'animated_name','ar':'الأسماء المتحركة','en':'Animated names'},
  {'id':'identity_card','ar':'بطاقات الهوية','en':'Identity cards'},
  {'id':'animated_room_background','ar':'خلفيات رومات متحركة','en':'Animated room themes'},
  {'id':'achievement_badge','ar':'شارات الإنجاز','en':'Achievement badges'},
  {'id':'mic_effect','ar':'مؤثرات المايك','en':'Mic effects'},
  {'id':'seasonal_item','ar':'الموسميات المحدودة','en':'Seasonal limited items'},
  {'id':'royal_bundle','ar':'المجموعات الملكية','en':'Royal bundles'},
  {'id':'seasonal_gift','ar':'الهدايا الموسمية','en':'Seasonal gifts'},
 ];
 String itemName(Map<String,dynamic> item){final englishName=(item['name_en']??'').toString().trim();return widget.english&&englishName.isNotEmpty?englishName:item['name'].toString();}

 @override void initState(){super.initState();load();}
 Future<void> load()async{
  if(mounted)setState(()=>loading=true);
  final db=Supabase.instance.client;
  try{
   final rows=await db.from('gifts').select('id,name,coin_price,is_active,sort_order,is_seasonal,starts_at,ends_at,rarity,animation_key').eq('is_active',true).order('sort_order');
   if(mounted)setState(()=>gifts=List<Map<String,dynamic>>.from(rows));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحميل كتالوج الهدايا.','Could not load the gift catalog.'))));
  }
  try{
   final rows=await db.from('store_items').select('id,item_code,category,name,name_en,asset_key,coin_price,description,description_en,rarity,animation_key,is_limited,starts_at,ends_at,stock_limit,stock_sold,campaign_key').eq('is_active',true).order('sort_order');
   final available=List<Map<String,dynamic>>.from(rows).where((x)=>(x['coin_price'] as num?)!=null&&((x['coin_price'] as num).toInt()>0)).toList();
   if(mounted)setState(()=>storeItems=available);
  }catch(e){debugPrint('Store items load: $e');}
  try{
   final packages=await db.from('coin_packages').select('id,package_code,price_usd,coin_amount,sort_order').eq('is_active',true).order('sort_order');
   final methods=await db.from('coin_payment_methods').select('id,method_name,instructions,account_label,account_value').eq('is_active',true).order('sort_order');
   final uid=db.auth.currentUser?.id;
   final requests=uid==null?[]:await db.from('coin_payment_requests').select('id,package_code,price_usd,coin_amount,status,review_note,created_at').eq('user_id',uid).order('created_at',ascending:false).limit(20);
   if(mounted)setState((){
    coinPackages=List<Map<String,dynamic>>.from(packages);
    paymentMethods=List<Map<String,dynamic>>.from(methods);
    paymentRequests=List<Map<String,dynamic>>.from(requests);
   });
  }catch(e){debugPrint('Coin top-up catalog load: $e');}
  try{
   final uid=db.auth.currentUser?.id;
   if(uid!=null){
    final wallet=await db.from('wallet_accounts').select('balance').eq('user_id',uid).maybeSingle();
    final inventory=await db.from('user_inventory').select('item_id').eq('user_id',uid);
    if(mounted)setState((){
     walletBalance=(wallet?['balance'] as num?)?.toInt()??0;
     walletUnavailable=false;
     ownedItemIds=List<Map<String,dynamic>>.from(inventory).map((x)=>x['item_id'].toString()).toSet();
    });
    final loadout=await db.from('user_cosmetic_loadout').select('slot,item_id').eq('user_id',uid);
    if(mounted)setState(()=>equippedSlots={for(final row in List<Map<String,dynamic>>.from(loadout)) row['slot'].toString():row['item_id'].toString()});
    final ownedIds=List<Map<String,dynamic>>.from(inventory).map((x)=>x['item_id'].toString()).toList();
    if(ownedIds.isNotEmpty){
     final ownedRows=await db.from('store_items').select('id,item_code,category,name,name_en,asset_key,coin_price,description,description_en,rarity,animation_key,is_limited,starts_at,ends_at,stock_limit,stock_sold,campaign_key').inFilter('id',ownedIds);
     if(mounted)setState((){
      final merged=<String,Map<String,dynamic>>{for(final row in storeItems)row['id'].toString():row};
      for(final row in List<Map<String,dynamic>>.from(ownedRows)){merged[row['id'].toString()]=row;}
      storeItems=merged.values.toList();
     });
    }
   }
  }catch(e){walletUnavailable=true;debugPrint('Store wallet/inventory load: $e');}
  if(mounted)setState(()=>loading=false);
 }
 List<Map<String,dynamic>> get visibleGifts=>gifts.where((g){
  final now=DateTime.now().toUtc();
  final start=DateTime.tryParse(g['starts_at']?.toString()??'');
  final end=DateTime.tryParse(g['ends_at']?.toString()??'');
  final inWindow=(start==null||!now.isBefore(start))&&(end==null||now.isBefore(end));
  return inWindow&&g['name'].toString().toLowerCase().contains(query.trim().toLowerCase());
 }).toList();
 List<Map<String,dynamic>> get visibleStoreItems=>storeItems.where((x){
  final now=DateTime.now().toUtc();
  final start=DateTime.tryParse(x['starts_at']?.toString()??'');
  final end=DateTime.tryParse(x['ends_at']?.toString()??'');
  final inWindow=(start==null||!now.isBefore(start))&&(end==null||now.isBefore(end));
  final owned=ownedItemIds.contains(x['id'].toString());
  return (owned||inWindow)&&(category=='all'||x['category']==category)&&
   (x['name'].toString().toLowerCase().contains(query.trim().toLowerCase())||(x['name_en']??'').toString().toLowerCase().contains(query.trim().toLowerCase()));
 }).toList();
 String? itemSlot(Map<String,dynamic> item)=>switch(item['category']){
  'profile_frame'||'animated_profile_frame'=>'profile_frame',
  'animated_name'=>'animated_name',
  'identity_card'=>'identity_card',
  'achievement_badge'=>'achievement_badge',
  _=>null,
 };
 Future<void> equipItem(Map<String,dynamic> item)async{
  final slot=itemSlot(item);if(slot==null)return;
  try{
   await Supabase.instance.client.rpc('equip_store_item',params:{'p_item_id':item['id'],'p_slot':slot});
   if(mounted)setState(()=>equippedSlots[slot]=item['id'].toString());
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تفعيل العنصر.','Cosmetic equipped.'))));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> requestCoinPackage(Map<String,dynamic> package)async{
  if(submittingPayment)return;
  if(paymentMethods.isEmpty){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('طرق الدفع غير مضافة حالياً. راجع الإدارة لاحقاً.','Payment methods are not configured yet. Please check back later.'))));return;}
  final reference=TextEditingController();
  Map<String,dynamic> method=paymentMethods.first;
  XFile? proof;
  final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
   backgroundColor:const Color(0xFF1A0D2D),title:Text(tr('طلب شحن العملات','Coin top-up request'),style:const TextStyle(color:Colors.white)),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text('${package['coin_amount']} ${tr('عملة','coins')}  •  \$${(package['price_usd'] as num).toStringAsFixed(2)}',style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),
    const SizedBox(height:12),
    DropdownButtonFormField<String>(value:method['id'].toString(),decoration:InputDecoration(labelText:tr('طريقة الدفع','Payment method')),items:paymentMethods.map((m)=>DropdownMenuItem(value:m['id'].toString(),child:Text(m['method_name'].toString()))).toList(),onChanged:(v){if(v!=null)setDialogState(()=>method=paymentMethods.firstWhere((m)=>m['id'].toString()==v));}),
    const SizedBox(height:10),
    Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF2A1744),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(method['account_label']?.toString()??'',style:const TextStyle(color:_gold,fontWeight:FontWeight.bold)),
     SelectableText(method['account_value']?.toString()??'',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
     const SizedBox(height:6),Text(method['instructions']?.toString()??'',style:const TextStyle(color:Colors.white70,height:1.45)),
    ])),
    const SizedBox(height:10),TextField(controller:reference,style:const TextStyle(color:Colors.white),decoration:InputDecoration(labelText:tr('رقم الحوالة (اختياري)','Transfer reference (optional)'))),
    const SizedBox(height:10),
    OutlinedButton.icon(onPressed:()async{final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1800);if(picked!=null)setDialogState(()=>proof=picked);},icon:const Icon(Icons.upload_file_rounded),label:Text(proof==null?tr('إرفاق صورة إثبات الدفع','Attach payment proof'):proof!.name)),
    if(proof!=null)Text(tr('تم اختيار صورة الإثبات.','Proof image selected.'),style:const TextStyle(color:Colors.greenAccent,fontSize:11)),
    const SizedBox(height:5),Text(tr('لا ترسل الطلب قبل إتمام التحويل وإرفاق الإثبات.','Submit only after completing the transfer and attaching proof.'),style:const TextStyle(color:Colors.white60,fontSize:10)),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:proof==null?null:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(tr('إرسال للمراجعة','Submit for review')))],
  )));
  if(confirmed!=true||proof==null){reference.dispose();return;}
  setState(()=>submittingPayment=true);
  String? uploadedPath;
  try{
   final user=Supabase.instance.client.auth.currentUser;if(user==null)throw StateError('No active session');
   final extension=proof!.name.toLowerCase().endsWith('.png')?'png':proof!.name.toLowerCase().endsWith('.webp')?'webp':'jpg';
   final mime=extension=='png'?'image/png':extension=='webp'?'image/webp':'image/jpeg';
   uploadedPath='${user.id}/coin-proof-${DateTime.now().microsecondsSinceEpoch}.$extension';
   await Supabase.instance.client.storage.from('coin-payment-proofs').upload(uploadedPath,File(proof!.path),fileOptions:FileOptions(contentType:mime,upsert:false));
   await Supabase.instance.client.rpc('submit_coin_payment_request',params:{'p_package_id':package['id'],'p_payment_method_id':method['id'],'p_proof_path':uploadedPath,'p_transfer_reference':reference.text.trim()});
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('وصل طلبك للإدارة. العملات تُضاف بعد الموافقة.','Your request was sent to admin. Coins are credited after approval.'))));
  }catch(e){
   if(uploadedPath!=null){try{await Supabase.instance.client.storage.from('coin-payment-proofs').remove([uploadedPath]);}catch(_){}}
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر إرسال الطلب: ','Could not submit request: ')+e.toString())));
  }
  finally{reference.dispose();if(mounted)setState(()=>submittingPayment=false);}
 }
 Future<void> purchaseItem(Map<String,dynamic> item)async{
  if(buying||ownedItemIds.contains(item['id'].toString()))return;
  final price=(item['coin_price'] as num).toInt();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
   backgroundColor:const Color(0xFF1A0D2D),
   title:Text(tr('تأكيد الشراء','Confirm purchase'),style:const TextStyle(color:Colors.white)),
   content:Text(tr('شراء ','Buy ')+itemName(item)+'؟ '+price.toString()+' '+tr('عملة','coins'),style:const TextStyle(color:Colors.white70)),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(tr('شراء','Buy')))],
  ));
  if(ok!=true)return;
  setState(()=>buying=true);
  try{
   final advanced=<String>{'animated_profile_frame','entrance_effect','animated_name','identity_card','animated_room_background','achievement_badge','mic_effect','seasonal_item','royal_bundle','seasonal_gift'}.contains(item['category']);
   await Supabase.instance.client.rpc(advanced?'purchase_advanced_store_item':'purchase_store_item',params:{'p_item_id':item['id']});
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم الشراء وإضافة العنصر إلى مكتبتك.','Purchase complete. The item is now in your library.'))));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().contains('Insufficient balance')?tr('رصيدك غير كافٍ.','Insufficient balance.'):e.toString())));
  }finally{if(mounted)setState(()=>buying=false);}
 }
 void previewStoreItem(Map<String,dynamic> item){
  final category=item['category']?.toString()??'';
  final icon=switch(category){
   'animated_profile_frame'=>Icons.auto_awesome_rounded,
   'entrance_effect'=>Icons.bolt_rounded,
   'animated_name'=>Icons.text_fields_rounded,
   'identity_card'=>Icons.badge_rounded,
   'animated_room_background'=>Icons.motion_photos_on_rounded,
   'achievement_badge'=>Icons.military_tech_rounded,
   'mic_effect'||'mic_frame'=>Icons.mic_rounded,
   'seasonal_item'||'seasonal_gift'=>Icons.redeem_rounded,
   'royal_bundle'=>Icons.workspace_premium_rounded,
   'profile_frame'=>Icons.account_circle_rounded,
   'room_background'=>Icons.wallpaper_rounded,
   _=>Icons.palette_rounded,
  };
  final owned=ownedItemIds.contains(item['id'].toString());
  final slot=itemSlot(item);
  showModalBottomSheet<void>(context:context,isScrollControlled:true,backgroundColor:Colors.transparent,builder:(ctx)=>Directionality(
   textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
   child:Container(
    padding:const EdgeInsets.fromLTRB(20,20,20,28),
    decoration:const BoxDecoration(
     gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF35105F),Color(0xFF170A2E),Color(0xFF090316)]),
     borderRadius:BorderRadius.vertical(top:Radius.circular(28)),
     border:Border(top:BorderSide(color:Color(0xFFC084FC),width:1.2)),
    ),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
     Container(width:48,height:4,decoration:BoxDecoration(color:const Color(0xFFB58CFF),borderRadius:BorderRadius.circular(8))),
     const SizedBox(height:18),
     Container(width:82,height:82,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.24),blurRadius:20)]),child:Icon(icon,size:40,color:const Color(0xFF24160A))),
     const SizedBox(height:12),
     Text(itemName(item),style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900),textAlign:TextAlign.center),
     const SizedBox(height:7),
     Text((widget.english?item['description_en']:item['description'])?.toString()??'',style:const TextStyle(color:Colors.white70,height:1.5),textAlign:TextAlign.center),
     const SizedBox(height:10),
     Wrap(alignment:WrapAlignment.center,spacing:8,runSpacing:8,children:[
      Chip(label:Text((item['rarity']??'common').toString()),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold)),
      if(item['is_limited']==true)Chip(label:Text(tr('عنصر محدود','Limited item')),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold)),
      if(item['stock_limit']!=null)Chip(label:Text(tr('المخزون ','Stock ')+(((item['stock_limit'] as num).toInt()-(item['stock_sold'] as num? ?? 0).toInt()).clamp(0,999999)).toString()),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold)),
     ]),
     if(slot==null&&<String>{'entrance_effect','room_background','animated_room_background','mic_frame','mic_effect'}.contains(category))
      Padding(padding:const EdgeInsets.only(top:8),child:Text(tr('بعد الشراء، تقدر تختار هذا التأثير من إعدادات الروم.','After purchase, choose this effect from the room settings.'),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white60,fontSize:11))),
     const SizedBox(height:8),
     Text(item['coin_price'].toString()+' '+tr('عملة','coins'),style:const TextStyle(color:_gold,fontSize:17,fontWeight:FontWeight.w900)),
     const SizedBox(height:16),
     SizedBox(width:double.infinity,child:owned
      ?(slot==null
       ?OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('مملوك بالفعل','Already owned')))
       :FilledButton(onPressed:equippedSlots[slot]==item['id'].toString()?null:(){Navigator.pop(ctx);equipItem(item);},style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(equippedSlots[slot]==item['id'].toString()?tr('مفعّل حالياً','Currently equipped'):tr('تفعيل العنصر','Equip item'))))
      :FilledButton(onPressed:buying||walletUnavailable||walletBalance<(item['coin_price'] as num).toInt()?null:(){Navigator.pop(ctx);purchaseItem(item);},style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(tr('شراء العنصر','Purchase item')))),
     const SizedBox(height:8),
     TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close'),style:const TextStyle(color:Colors.white70))),
    ]),
   ),
  ));
 }
 void openGift(Map<String,dynamic> gift){
  showModalBottomSheet<void>(context:context,backgroundColor:Colors.transparent,isScrollControlled:true,builder:(ctx)=>Directionality(
   textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
   child:Container(
    padding:const EdgeInsets.fromLTRB(20,18,20,26),
    decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF35105F),Color(0xFF170A2E),Color(0xFF090316)]),borderRadius:BorderRadius.vertical(top:Radius.circular(28)),border:Border(top:BorderSide(color:Color(0xFFC084FC),width:1.2))),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
     Container(width:46,height:4,decoration:BoxDecoration(color:const Color(0xFFB58CFF),borderRadius:BorderRadius.circular(8))),
     const SizedBox(height:18),
     Container(width:76,height:76,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.25),blurRadius:20)]),child:const Icon(Icons.card_giftcard_rounded,size:38,color:Color(0xFF24160A))),
     const SizedBox(height:12),
     Text(gift['name'].toString(),style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900)),
     if(gift['is_seasonal']==true)Padding(padding:const EdgeInsets.only(top:7),child:Chip(label:Text(tr('هدية موسمية','Seasonal gift')),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold))),
     const SizedBox(height:6),
     Text('${gift['coin_price']} ${tr('عملة','coins')}',style:const TextStyle(color:_gold,fontWeight:FontWeight.w800)),
     const SizedBox(height:12),
     Text(tr('تقدر ترسل هذه الهدية إلى أحد أعضاء المجتمع من داخل الغرفة الصوتية.','You can send this gift to a community member from inside a voice room.'),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70,height:1.5)),
     const SizedBox(height:18),
     SizedBox(width:double.infinity,child:FilledButton(onPressed:()=>Navigator.pop(ctx),style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),padding:const EdgeInsets.symmetric(vertical:14)),child:Text(tr('تمام','Got it'),style:const TextStyle(fontWeight:FontWeight.w900)))),
    ]),
   ),
  ));
 }
 @override Widget build(BuildContext context){
  final shown=visibleGifts;
  return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
   backgroundColor:const Color(0xFF090316),
   appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,elevation:0,title:Text(tr('متجر Alfredo','Alfredo Store'),style:const TextStyle(fontWeight:FontWeight.w900)),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh_rounded,color:_gold))]),
   body:Container(
    decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),Color(0xFF090316)],stops:[0,.42,1])),
    child:RefreshIndicator(color:_gold,onRefresh:load,child:ListView(
     padding:const EdgeInsets.fromLTRB(16,14,16,28),
     children:[
      Container(
       padding:const EdgeInsets.all(18),
       decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF54208B),Color(0xFF210B42),Color(0xFF10051F)]),borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0xB8C084FC)),boxShadow:[BoxShadow(color:_purple.withOpacity(.25),blurRadius:22)]),
       child:Row(children:[
        Container(width:62,height:62,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.3),blurRadius:16)]),child:const Icon(Icons.workspace_premium_rounded,size:34,color:Color(0xFF24160A))),
        const SizedBox(width:13),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         Text(tr('ارتقِ بعالمك','Upgrade your world'),style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w900)),
         const SizedBox(height:4),
         Text(tr('مستويات VIP ومكافآت حصرية','VIP levels and exclusive rewards'),style:const TextStyle(color:Color(0xFFE9D5FF),fontSize:11)),
         const SizedBox(height:10),
         Align(alignment:AlignmentDirectional.centerStart,child:FilledButton(
          onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>VipScreen(english:widget.english))),
          style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A),padding:const EdgeInsets.symmetric(horizontal:17,vertical:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
          child:Text(tr('استكشف VIP','Explore VIP'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:11)),
         )),
        ])),
       ]),
      ),
      const SizedBox(height:22),
      Container(
       padding:const EdgeInsets.all(16),
       decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF32105F),Color(0xFF180A2D)]),borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0x88C084FC))),
       child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[const Icon(Icons.account_balance_wallet_rounded,color:_gold),const SizedBox(width:8),Expanded(child:Text(tr('شحن رصيد العملات','Top up coin wallet'),style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w900)))]),
        const SizedBox(height:5),Text(tr('اختر الباقة، حوّل المبلغ، وأرسل الإثبات. الإدارة تراجع الطلب وتضيف العملات بعد الموافقة.','Choose a package, transfer the amount, and submit proof. Admin reviews and credits coins after approval.'),style:const TextStyle(color:Colors.white70,fontSize:11,height:1.45)),
        const SizedBox(height:12),
        if(coinPackages.isEmpty)Text(tr('باقات الشحن غير متاحة حالياً.','Coin packages are not available right now.'),style:const TextStyle(color:Colors.white60,fontSize:11))
        else Wrap(spacing:8,runSpacing:8,children:coinPackages.map((p)=>SizedBox(width:MediaQuery.of(context).size.width*.39,child:OutlinedButton(
         onPressed:submittingPayment?null:()=>requestCoinPackage(p),
         style:OutlinedButton.styleFrom(side:const BorderSide(color:_gold),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:10)),
         child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(p['package_code']=='legend_1300k')Text(tr('أفضل قيمة','BEST VALUE'),style:const TextStyle(color:Colors.greenAccent,fontSize:8,fontWeight:FontWeight.w900)),
          Text('${p['coin_amount']} 💎',style:const TextStyle(color:_gold,fontWeight:FontWeight.w900,fontSize:12)),
          Text('USD '+(p['price_usd'] as num).toStringAsFixed(2),style:const TextStyle(fontSize:10)),
         ]),
        ))).toList()),
        if(submittingPayment)const Padding(padding:EdgeInsets.only(top:8),child:LinearProgressIndicator(color:_gold,backgroundColor:Colors.white12)),
        if(paymentRequests.isNotEmpty)...[
         const SizedBox(height:14),Text(tr('طلبات الشحن السابقة','Recent top-up requests'),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
         ...paymentRequests.take(5).map((r)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,
          leading:Icon(r['status']=='approved'?Icons.check_circle:r['status']=='rejected'?Icons.cancel_outlined:Icons.hourglass_top_rounded,color:r['status']=='approved'?Colors.greenAccent:r['status']=='rejected'?Colors.redAccent:_gold),
          title:Text('${r['coin_amount']} 💎 • \$${(r['price_usd'] as num).toStringAsFixed(2)}',style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.bold)),
          subtitle:Text((r['status']=='approved'?tr('تمت الموافقة','Approved'):r['status']=='rejected'?tr('مرفوض: ','Rejected: ')+(r['review_note']??'').toString():tr('قيد مراجعة الإدارة','Pending admin review')),style:const TextStyle(color:Colors.white60,fontSize:10)),
         )),
        ],
       ]),
      ),
      const SizedBox(height:22),
      Row(children:[Expanded(child:Text(tr('كتالوج الهدايا','Gift catalog'),style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w900))),Text('${gifts.length} ${tr('هدية متاحة','available gifts')}',style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:10))]),
      const SizedBox(height:12),
      TextField(
       onChanged:(v)=>setState(()=>query=v),
       style:const TextStyle(color:Colors.white),
       decoration:InputDecoration(
        hintText:tr('ابحث عن هدية...','Search gifts...'),hintStyle:const TextStyle(color:Color(0xFFAA98C8)),
        prefixIcon:const Icon(Icons.search_rounded,color:_gold),filled:true,fillColor:const Color(0xD9170A2E),
        contentPadding:const EdgeInsets.symmetric(vertical:13),
        enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:const BorderSide(color:Color(0x887C3AED))),
        focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:const BorderSide(color:_gold,width:1.3)),
       ),
      ),
      const SizedBox(height:14),
      if(loading)const Padding(padding:EdgeInsets.all(30),child:Center(child:CircularProgressIndicator(color:_gold)))
      else if(shown.isEmpty)Padding(padding:const EdgeInsets.all(28),child:Center(child:Text(tr('ماكو هدايا مطابقة حالياً.','No matching gifts found.'),style:const TextStyle(color:Colors.white70))))
      else GridView.builder(
       shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:shown.length,
       gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:.78),
       itemBuilder:(context,index){
        final g=shown[index];
        return Material(color:Colors.transparent,child:InkWell(borderRadius:BorderRadius.circular(18),onTap:()=>openGift(g),child:Ink(
         decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xE6291252),Color(0xF20D061B)]),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x887C3AED)),boxShadow:[BoxShadow(color:_purple.withOpacity(.16),blurRadius:13)]),
         child:Padding(padding:const EdgeInsets.all(9),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
          Container(width:48,height:48,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B),Color(0xFFB7791F)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.2),blurRadius:12)]),child:const Icon(Icons.card_giftcard_rounded,color:Color(0xFF24160A),size:24)),
          const SizedBox(height:9),
          Text(g['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w800)),
          if(g['is_seasonal']==true)Text(tr('موسمية','Seasonal'),style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:8,fontWeight:FontWeight.w800)),
          const SizedBox(height:5),
          Text('${g['coin_price']} ${tr('عملة','coins')}',maxLines:1,style:const TextStyle(color:_gold,fontSize:9,fontWeight:FontWeight.w800)),
          const SizedBox(height:7),
          Text(tr('تفاصيل','Details'),style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:9,fontWeight:FontWeight.w700)),
         ])),
        )));
       },
      ),
      const SizedBox(height:20),
      Row(children:[
       Expanded(child:Text(tr('الإطارات والزخارف','Frames & room cosmetics'),style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w900))),
       Text(tr('رصيدك: ','Balance: ')+walletBalance.toString()+' 💎',style:const TextStyle(color:_gold,fontSize:11,fontWeight:FontWeight.w900)),
      ]),
      const SizedBox(height:10),
      SizedBox(height:38,child:ListView(scrollDirection:Axis.horizontal,children:_storeCategories.map((cat)=>Padding(
       padding:const EdgeInsetsDirectional.only(end:7),
       child:ChoiceChip(
        label:Text(widget.english?cat['en']!:cat['ar']!),
        selected:category==cat['id'],
        onSelected:(_)=>setState(()=>category=cat['id']!),
        selectedColor:_gold,
        backgroundColor:const Color(0xFF24123B),
        side:BorderSide(color:category==cat['id']?_gold:Colors.white24),
        labelStyle:TextStyle(color:category==cat['id']?const Color(0xFF24123B):Colors.white70,fontSize:10,fontWeight:FontWeight.bold),
       ),
      )).toList())),
      const SizedBox(height:10),
      if(walletUnavailable)
       Padding(padding:const EdgeInsets.only(bottom:10),child:Text(tr('تعذر قراءة المحفظة. حدّث الصفحة قبل الشراء.','Wallet could not be read. Refresh before purchasing.'),style:const TextStyle(color:Colors.orangeAccent,fontSize:11)))
      else if(visibleStoreItems.isEmpty)
       Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xD9170A2E),borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0x557C3AED))),child:Text(tr('العناصر تظهر هنا بعد أن تحدد الإدارة أسعارها وتفعّلها.','Items appear here after the admin sets prices and activates them.'),style:const TextStyle(color:Colors.white60,fontSize:11,height:1.5)))
      else
       ...visibleStoreItems.map((item){
        final stockLimit=(item['stock_limit'] as num?)?.toInt();
        final stockSold=(item['stock_sold'] as num?)?.toInt()??0;
        final soldOut=stockLimit!=null&&stockSold>=stockLimit;
        final icon=switch(item['category']){
         'profile_frame'=>Icons.account_circle_rounded,
         'room_background'=>Icons.wallpaper_rounded,
         'mic_frame'||'mic_effect'=>Icons.mic_rounded,
         'animated_profile_frame'=>Icons.auto_awesome_rounded,
         'entrance_effect'=>Icons.bolt_rounded,
         'animated_name'=>Icons.text_fields_rounded,
         'identity_card'=>Icons.badge_rounded,
         'animated_room_background'=>Icons.motion_photos_on_rounded,
         'achievement_badge'=>Icons.military_tech_rounded,
         'seasonal_item'=>Icons.calendar_month_rounded,
         'seasonal_gift'=>Icons.redeem_rounded,
         'royal_bundle'=>Icons.workspace_premium_rounded,
         _=>Icons.palette_rounded,
        };
        return Card(
         color:const Color(0xD9170A2E),
         shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15),side:const BorderSide(color:Color(0x557C3AED))),
         child:ListTile(
          onTap:()=>previewStoreItem(item),
          leading:Container(width:42,height:42,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFF54208B),Color(0xFF210B42)]),border:Border.all(color:_gold.withOpacity(.6))),child:Icon(icon,color:_gold)),
          title:Text(itemName(item),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:12)),
          subtitle:Text([
            item['coin_price'].toString()+' '+tr('عملة','coins'),
            ((widget.english?item['description_en']:item['description'])??'').toString(),
            tr('الندرة: ','Rarity: ')+(item['rarity']??'common').toString(),
            item['is_limited']==true?tr('عنصر محدود','Limited item'):'',
            item['stock_limit']!=null?tr('المتبقي: ','Remaining: ')+(((item['stock_limit'] as num).toInt()-(item['stock_sold'] as num? ?? 0).toInt()).clamp(0,999999)).toString():'',
          ].where((v)=>v.trim().isNotEmpty).join(' • '),maxLines:3,overflow:TextOverflow.ellipsis,style:const TextStyle(color:_gold,fontSize:10,height:1.4)),
          trailing:ownedItemIds.contains(item['id'].toString())
           ?(itemSlot(item)==null
             ?Text(tr('مملوك','Owned'),style:const TextStyle(color:Colors.greenAccent,fontWeight:FontWeight.w900,fontSize:11))
             :TextButton(onPressed:equippedSlots[itemSlot(item)]==item['id'].toString()?null:()=>equipItem(item),child:Text(equippedSlots[itemSlot(item)]==item['id'].toString()?tr('مفعّل','Equipped'):tr('تفعيل','Equip'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900,fontSize:11))))
           :FilledButton(
            onPressed:buying||walletUnavailable||soldOut||walletBalance<(item['coin_price'] as num).toInt()?null:()=>purchaseItem(item),
            style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A),disabledBackgroundColor:Colors.white12,disabledForegroundColor:Colors.white54,padding:const EdgeInsets.symmetric(horizontal:14,vertical:8)),
            child:Text(soldOut?tr('نفد المخزون','Sold out'):walletUnavailable?tr('غير متاح','Unavailable'):walletBalance<(item['coin_price'] as num).toInt()?tr('رصيد غير كافٍ','Low balance'):tr('شراء','Buy'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:11)),
           ),
         ),
        );
       }),
      const SizedBox(height:16),
      Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xD9170A2E),borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0x557C3AED))),child:Row(children:[const Icon(Icons.info_outline_rounded,color:_gold,size:18),const SizedBox(width:9),Expanded(child:Text(tr('اشحن عبر طريقة الدفع التي تحددها الإدارة، وأرسل إثبات التحويل للمراجعة. تُضاف العملات بعد الموافقة. اشتراك VIP منفصل.','Use an admin-configured payment method and submit your transfer proof for review. Coins are credited after approval. VIP subscription is separate.'),style:const TextStyle(color:Colors.white60,fontSize:10,height:1.4)))])),
     ],
    )),
   ),
  ));
 }

}

class VipScreen extends StatefulWidget{
 const VipScreen({super.key,required this.english,this.showSupport=false});
 final bool english,showSupport;
 @override State<VipScreen> createState()=>_VipScreenState();
}
class _VipScreenState extends State<VipScreen>{
 Map<String,dynamic> progress={};bool loading=true;int selected=1;
 String tr(String a,String b)=>widget.english?b:a;
 static const gold=_gold,black=Color(0xFF090316);
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final p=await AppDataService.instance.fetchMyProgress();if(mounted)setState(() { progress=p; selected=((p['vip_level']??1) as num).toInt().clamp(1,10).toInt(); });}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>loading=false);}}
 List<Map<String,dynamic>> rewards()=>[
 {'icon':Icons.crop_free,'name':tr('إطار الصورة','Avatar frame'),'desc':tr('إطار شخصي حصري','Exclusive profile frame')},
 {'icon':Icons.verified,'name':tr('شعار بجانب الاسم','Name emblem'),'desc':tr('شارة تظهر في الرومات والدردشة','Badge in rooms and chat')},
 {'icon':Icons.auto_awesome,'name':tr('دخولية الروم','Room entrance'),'desc':tr('مؤثر بصري عند دخول الروم','Visual room entrance effect')},
 {'icon':Icons.mic,'name':tr('إطار المايك','Mic frame'),'desc':tr('تصميم خاص لمقعد المايك','Special mic seat design')},
 {'icon':Icons.workspace_premium,'name':tr('لقب حصري','Exclusive title'),'desc':tr('لقب مميز في الملف الشخصي','Profile title')},
 {'icon':Icons.card_giftcard,'name':tr('مؤثرات الهدايا','Gift effects'),'desc':tr('مؤثرات هدايا خاصة','Exclusive gift effects')},
 ];
 Widget art(Map<String,dynamic> r) {
    final colors = vipPalette(selected);
    return Container(
      height: 126, padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: colors,
        ),
        border: Border.all(color: const Color(0x99C084FC), width: 1.2),
        boxShadow:[BoxShadow(color:_purple.withOpacity(.22),blurRadius:16)],
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(
          painter: _VipOrnamentPainter(level: selected),
        )),
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withOpacity(.20),
              border: Border.all(color: colors.last.withOpacity(.85), width: 1.5),
            ),
            child: Icon(r['icon'] as IconData, size: 31, color: colors.last),
          ),
          const SizedBox(height: 5),
          Text('SVIP '+selected.toString().padLeft(2, '0'),
            style: TextStyle(color: colors.last, fontWeight: FontWeight.w900)),
          Text(tr('تصميم حصري للمستوى','Exclusive level artwork'),
            style: const TextStyle(color: Colors.white70, fontSize: 9)),
        ]),
      ]),
    );
  }

  Widget levelArtwork(int level) {
    final colors = vipPalette(level);
    const emblems = <IconData>[
      Icons.star, Icons.shield, Icons.military_tech, Icons.auto_awesome,
      Icons.diamond, Icons.workspace_premium, Icons.local_fire_department,
      Icons.bolt, Icons.verified, Icons.diamond,
    ];
    return Container(
      height: 154, margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: colors,
        ),
        border: Border.all(color: const Color(0xB8C084FC), width: 1.35),
        boxShadow:[BoxShadow(color:_purple.withOpacity(.26),blurRadius:24,spreadRadius:1)],
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(
          painter: _VipOrnamentPainter(level: level),
        )),
        Center(child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(emblems[level - 1], size: 48, color: colors.last),
            const SizedBox(height: 4),
            Text('SVIP '+level.toString().padLeft(2, '0'),
              style: TextStyle(
                color: colors.last, fontSize: 24, letterSpacing: 2,
                fontWeight: FontWeight.w900,
              )),
            Text(tr('شارة ومظهر خاص بهذا المستوى',
                'A distinct emblem for this level'),
              style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ],
        )),
      ]),
    );
  }

  List<Color> vipPalette(int level) {
    const palettes = <List<Color>>[
      [Color(0xFF667085), Color(0xFF222B3A), Color(0xFFE2E8F0)],
      [Color(0xFF167C9B), Color(0xFF082B4A), Color(0xFF7DE3FF)],
      [Color(0xFF167A63), Color(0xFF062F2A), Color(0xFF9AF2C9)],
      [Color(0xFF7650B8), Color(0xFF241047), Color(0xFFD8B8FF)],
      [Color(0xFF285CB8), Color(0xFF0A1D50), Color(0xFF9BC8FF)],
      [Color(0xFFB13B55), Color(0xFF470D24), Color(0xFFFFB4C4)],
      [Color(0xFFB58A24), Color(0xFF49300A), Color(0xFFFFE7A0)],
      [Color(0xFFB85D35), Color(0xFF4B1C12), Color(0xFFFFC49B)],
      [Color(0xFF8A8FA8), Color(0xFF27283D), Color(0xFFF0EEFF)],
      [Color(0xFFB58A24), Color(0xFF160E35), Color(0xFFFFF0B0)],
    ];
    return palettes[level.clamp(1, 10).toInt() - 1];
  }

  void preview(Map<String,dynamic> r,bool unlocked){showModalBottomSheet(context:context,backgroundColor:Colors.transparent,barrierColor:Colors.black.withOpacity(.72),shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(26))),builder:(ctx)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[Text(r['name'].toString(),style:const TextStyle(color:gold,fontSize:20,fontWeight:FontWeight.bold)),const SizedBox(height:14),SizedBox(width:190,child:art(r)),const SizedBox(height:12),Text(r['desc'].toString(),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70)),Text(unlocked?tr('مفتوح ضمن مستواك','Unlocked at your level'):tr('يفتح عند SVIP '+selected.toString(),'Unlocks at SVIP '+selected.toString()),style:const TextStyle(color:gold)),TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close'),style:const TextStyle(color:gold)))]))));}
 @override Widget build(BuildContext context){
 final current=((progress['vip_level']??1) as num).toInt().clamp(1,10),points=((progress['vip_points']??0) as num).toInt(),active=progress['vip_subscription_active']==true;
 if(widget.showSupport)return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('مستوى الدعم','Support level'))),body:ListView(children:[ListTile(title:Text('Level '+(progress['support_level']??1).toString())),...List.generate(100,(i)=>ListTile(leading:const Icon(Icons.diamond,color:gold),title:Text(tr('مستوى الدعم ','Support level ')+(i+1).toString()),subtitle:Text((i*2500).toString()+' 💎')))])));
 return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(backgroundColor:black,appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:gold,title:Text(tr('نادي VIP الملكي','Royal VIP Club'))),body:loading?const Center(child:CircularProgressIndicator(color:gold)):Stack(children:[const Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),black])))),ListView(padding:const EdgeInsets.all(16),children:[
 Center(child:Text('SVIP',style:TextStyle(color:gold,fontSize:28,fontWeight:FontWeight.w900,letterSpacing:3))),const SizedBox(height:12),
 levelArtwork(selected),
 SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,children:List.generate(10,(i){final n=10-i;return Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:ChoiceChip(label:Text('SVIP'+n.toString()),selected:selected==n,onSelected:(_)=>setState(()=>selected=n),selectedColor:gold,backgroundColor:const Color(0xD9170A2E),labelStyle:TextStyle(color:selected==n?black:Colors.white70),side:BorderSide(color:selected==n?gold:Colors.white24)));}))),
 const SizedBox(height:14),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF35105F),Color(0xFF170A2E),Color(0xFF090316)]),border:Border.all(color:gold)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('SVIP '+selected.toString(),style:const TextStyle(color:Color(0xFFFFE8A6),fontSize:25,fontWeight:FontWeight.w900)),Text(selected<=current?tr('هذا المستوى مفتوح لحسابك','This level is unlocked'):tr('شاهد مكافآت المستوى القادم','Preview the next level rewards'),style:const TextStyle(color:Colors.white70)),const SizedBox(height:10),Text(tr('نقاطك: ','Your points: ')+points.toString(),style:const TextStyle(color:gold)),const SizedBox(height:6),LinearProgressIndicator(value:selected<=current?1:((points-(selected-1)*10000)/10000).clamp(0.0,1.0),color:gold,backgroundColor:Colors.white24),Text(tr('المطلوب: ','Required: ')+(selected*10000).toString()+tr(' نقطة',' points'),style:const TextStyle(color:Colors.white60,fontSize:11))])),
 const SizedBox(height:20),Row(children:[Expanded(child:Text(tr('المكافآت الحصرية','Exclusive rewards'),style:const TextStyle(color:Color(0xFFFFE8A6),fontSize:19,fontWeight:FontWeight.bold))),Text(tr('اضغط لمعاينة التصميم','Tap to preview'),style:const TextStyle(color:Colors.white54,fontSize:10))]),const SizedBox(height:10),
 GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:.82,children:rewards().map((r){final unlocked=selected<=current;return InkWell(onTap:()=>preview(r,unlocked),child:Container(padding:const EdgeInsets.all(8),decoration:BoxDecoration(color:const Color(0xFF1B0609),borderRadius:BorderRadius.circular(15),border:Border.all(color:gold.withOpacity(.45))),child:Column(children:[Expanded(child:art(r)),const SizedBox(height:7),Text(r['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.bold)),Icon(unlocked?Icons.check_circle:Icons.lock_outline,color:unlocked?Colors.greenAccent:gold,size:15)])));}).toList()),
 const SizedBox(height:18),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFF1B0609),borderRadius:BorderRadius.circular(17),border:Border.all(color:gold)),child:Column(children:[Text(tr('اشتراك شهري 4.99 دولار','Monthly subscription \$4.99'),style:const TextStyle(color:gold,fontWeight:FontWeight.bold,fontSize:17)),Text(active?tr('اشتراكك فعال حالياً','Subscription active'):tr('اشترك لتفعيل امتيازات VIP','Subscribe to activate VIP'),style:const TextStyle(color:Colors.white70)),const SizedBox(height:8),FilledButton(onPressed:()=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('الدفع غير مفعّل بعد. لم يتم خصم أي مبلغ.','Payments are not enabled yet. No charge was made.')))),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:black),child:Text(tr('اشتراك وتفعيل الامتيازات','Subscribe and activate benefits')))])),
 Text(tr('مستواك الحالي VIP ','Your current VIP level ')+current.toString(),textAlign:TextAlign.center,style:const TextStyle(color:gold,fontWeight:FontWeight.bold))
 ] )])));
 }
}
class _VipOrnamentPainter extends CustomPainter {
  _VipOrnamentPainter({required this.level});
  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    const accents = <Color>[
      Color(0xFFE2E8F0), Color(0xFF7DE3FF), Color(0xFF9AF2C9),
      Color(0xFFD8B8FF), Color(0xFF9BC8FF), Color(0xFFFFB4C4),
      Color(0xFFFFE7A0), Color(0xFFFFC49B), Color(0xFFF0EEFF),
      Color(0xFFFFF0B0),
    ];
    final accent = accents[level.clamp(1, 10).toInt() - 1];
    final stroke = Paint()
      ..color = accent.withOpacity(.58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;
    final fill = Paint()..color = accent.withOpacity(.14);
    final rect = Rect.fromLTWH(7, 7, size.width - 14, size.height - 14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)), stroke,
    );
    final center = Offset(size.width / 2, size.height / 2);
    final radius = 38.0 + (level % 3) * 4;
    canvas.drawCircle(center, radius, stroke);
    canvas.drawCircle(center, radius - 7, stroke);
    for (var i = 0; i < 8; i++) {
      final angle = i * 3.141592653589793 / 4;
      final point = Offset(
        center.dx + radius * 1.12 * (i.isEven ? 1 : -1) * _cos(angle),
        center.dy + radius * 1.12 * _sin(angle),
      );
      canvas.drawCircle(point, 2.2, fill);
    }
    final diamond = Path()
      ..moveTo(center.dx, center.dy - 17)
      ..lineTo(center.dx + 13, center.dy)
      ..lineTo(center.dx, center.dy + 17)
      ..lineTo(center.dx - 13, center.dy)
      ..close();
    canvas.drawPath(diamond, stroke);
  }

  double _cos(double value) {
    const table = [1.0, .7071, 0.0, -.7071, -1.0, -.7071, 0.0, .7071];
    return table[((value / (3.141592653589793 / 4)).round()) % 8];
  }

  double _sin(double value) {
    const table = [0.0, .7071, 1.0, .7071, 0.0, -.7071, -1.0, -.7071];
    return table[((value / (3.141592653589793 / 4)).round()) % 8];
  }

  @override
  bool shouldRepaint(covariant _VipOrnamentPainter oldDelegate) =>
      oldDelegate.level != level;
}
).hasMatch(code.text.trim())||reason.text.trim().length<3){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('الـ ID لازم يكون 8 أرقام، واكتب سبب التغيير.','ID must contain 8 digits and a reason is required.'))));
   }else{try{
    await Supabase.instance.client.rpc('admin_change_member_code',params:{'p_user_id':member['user_id'],'p_new_code':code.text.trim(),'p_reason':reason.text.trim()});
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تغيير ID العضو وتسجيل العملية.','Member ID changed and action logged.'))));
    await load();
   }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  }
  code.dispose();reason.dispose();
 }

 Future<void> grantVip(Map<String,dynamic> member)async{
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('تفعيل VIP لمدة 30 يوماً','Grant 30-day VIP')),content:Text(tr('سيتم تمديد اشتراك VIP للعضو 30 يوماً. لا توجد عملية دفع حقيقية حالياً.','This grants or extends the member VIP subscription by 30 days. No real payment is processed.')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('تفعيل','Activate')))]));
  if(ok==true){try{await Supabase.instance.client.rpc('admin_activate_vip_subscription',params:{'p_user_id':member['user_id']});if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تفعيل VIP لمدة 30 يوماً.','VIP activated for 30 days.'))));await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 }

 bool isBanned(Map<String,dynamic> m)=>restrictions.any((r)=>r['user_id']==m['user_id']&&r['status']=='banned'&&(r['expires_at']==null||DateTime.tryParse(r['expires_at'].toString())?.isAfter(DateTime.now().toUtc())==true));
 Future<void> toggleBan(Map<String,dynamic> m)async{
  final banned=isBanned(m);String reason='';
  if(!banned){final c=TextEditingController();final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(tr('حظر العضو','Ban member')),content:TextField(controller:c,maxLines:3,decoration:InputDecoration(hintText:tr('سبب الحظر','Reason for ban'))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('حظر','Ban')))]));if(ok!=true||c.text.trim().length<3){c.dispose();return;}reason=c.text.trim();c.dispose();}
  try{await Supabase.instance.client.rpc('set_user_ban',params:{'p_user_id':m['user_id'],'p_banned':!banned,'p_reason':banned?'Unbanned by administration':reason,'p_expires_at':null});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> adjustWallet(Map<String,dynamic> m,int sign)async{
  final amount=TextEditingController(),reason=TextEditingController();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(backgroundColor:_panel,title:Text(sign>0?tr('إضافة رصيد مجاني','Grant free wallet credit'):tr('خصم من الرصيد','Debit wallet')),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr('المبلغ بالعملات','Amount in coins'))),TextField(controller:reason,maxLength:300,decoration:InputDecoration(labelText:tr('سبب العملية','Reason')))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('تأكيد','Confirm')))]));
  if(ok==true){try{
    final value=int.tryParse(amount.text.trim());
    if(value==null||value<=0)throw ArgumentError(tr('أدخل مبلغاً صحيحاً أكبر من صفر.','Enter a valid amount greater than zero.'));
    if(reason.text.trim().length<3)throw ArgumentError(tr('اكتب سبب العملية.','Enter a reason for this operation.'));
    if(sign>0){
      await Supabase.instance.client.rpc('admin_grant_wallet_credit',params:{'p_user_id':m['user_id'],'p_amount':value,'p_reason':reason.text.trim()});
    }else{
      await Supabase.instance.client.rpc('admin_adjust_wallet',params:{'p_user_id':m['user_id'],'p_amount_delta':-value,'p_reason':reason.text.trim()});
    }
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(sign>0?tr('تمت إضافة الرصيد واحتساب نقاط VIP.','Credit added and VIP points updated.'):tr('تم خصم الرصيد.','Wallet debited.'))));
    await load();
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  amount.dispose();reason.dispose();
 }
 @override
  Widget build(BuildContext context) {
    final canManage = widget.role == 'admin' || widget.role == 'super_admin';
    return Directionality(
      textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          title: Text(tr('لوحة الإدارة', 'Admin panel')),
          actions: [
            if (canManage) IconButton(onPressed: addGift, icon: const Icon(Icons.card_giftcard)),
            IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(14),
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)),
                    child: Text(tr('صلاحيتك: ', 'Your role: ') + widget.role,
                        style: const TextStyle(color: _gold, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 16),
                  Text(tr('إدارة الأعضاء', 'Member management'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...members.map((m) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((m['display_name'] ?? 'Member').toString()),
                          subtitle: Text('ID: ' + (m['user_code'] ?? '').toString() + ' • ' + (m['role'] ?? 'member').toString(),
                              style: const TextStyle(color: _muted)),
                          trailing: canManage
                              ? PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'credit') {
                                      adjustWallet(m, 1);
                                    } else if (v == 'debit') {
                                      adjustWallet(m, -1);
                                    } else if (v == 'vip') {
                                      grantVip(m);
                                    } else if (v == 'ban' || v == 'unban') {
                                      toggleBan(m);
                                    } else {
                                      changeRole(m, v);
                                    }
                                  },
                                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                                    PopupMenuItem(value: 'member', child: Text(tr('عضو', 'Member'))),
                                    PopupMenuItem(value: 'support', child: Text(tr('دعم فني', 'Support'))),
                                    if (widget.role == 'super_admin')
                                      const PopupMenuItem(value: 'admin', child: Text('Admin')),
                                    if (widget.role == 'super_admin')
                                      PopupMenuItem(value: 'credit', child: Text(tr('إضافة رصيد', 'Credit wallet'))),
                                    if (widget.role == 'super_admin')
                                      PopupMenuItem(value: 'debit', child: Text(tr('خصم رصيد', 'Debit wallet'))),
                                    if (widget.role == 'super_admin')
                                      PopupMenuItem(value: 'vip', child: Text(tr('تفعيل VIP لمدة 30 يوماً', 'Grant VIP for 30 days'))),
                                    PopupMenuItem(
                                      value: isBanned(m) ? 'unban' : 'ban',
                                      child: Text(isBanned(m) ? tr('إلغاء الحظر', 'Unban') : tr('حظر العضو', 'Ban member')),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      )),
                  const SizedBox(height: 18),
                  Text(tr('إدارة الرومات', 'Room management'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...rooms.map((r) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((r['name'] ?? '').toString()),
                          subtitle: Text((r['status'] ?? '').toString() + ' • ' + (r['mic_count'] ?? 8).toString() + ' mics',
                              style: const TextStyle(color: _muted)),
                          trailing: canManage
                              ? PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'delete') {
                                      deleteRoom(r);
                                    } else {
                                      changeRoom(r, v);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(value: 'open', child: Text(tr('فتح الغرفة', 'Open room'))),
                                    PopupMenuItem(value: 'closed', child: Text(tr('إغلاق الغرفة', 'Close room'))),
                                    PopupMenuItem(value: 'suspended', child: Text(tr('تعليق الغرفة', 'Suspend room'))),
                                    PopupMenuItem(value: 'delete', child: Text(tr('حذف الغرفة', 'Delete room'))),
                                  ],
                                )
                              : null,
                        ),
                      )),
                  const SizedBox(height: 18),
                  Text(tr('كتالوج الهدايا', 'Gift catalog'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...gifts.map((g) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((g['name'] ?? '').toString()),
                          subtitle: Text((g['coin_price'] ?? 0).toString() + ' coins' +
                            (g['is_seasonal']==true ? ' • '+tr('موسمية','Seasonal') : '') +
                            ' • '+(g['rarity']??'common').toString(),
                            style: const TextStyle(color: _muted)),
                          trailing: canManage ? Row(mainAxisSize:MainAxisSize.min,children:[
                           IconButton(icon:const Icon(Icons.edit,color:_gold),onPressed:()=>editGift(g)),
                           Switch(value:g['is_active']==true,onChanged:(_)=>toggleGift(g)),
                          ]) : null,
                        ),
                      )),
                  const SizedBox(height: 18),
                  Text(tr('عناصر المتجر','Store items'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...storeItems.map((item) => Card(
                    color: _panel,
                    child: ListTile(
                      title: Text(widget.english?(item['name_en']??item['name']).toString():(item['name']??'').toString()),
                      subtitle: Text((item['category'] ?? '').toString() + ' • ' +
                        (item['coin_price'] == null ? tr('السعر غير محدد','Price not set') : item['coin_price'].toString() + ' coins') +
                        (item['is_active'] == true ? ' • ' + tr('متاح','Active') : ' • ' + tr('متوقف','Inactive')) +
                        ' • ' + (item['rarity']??'common').toString() +
                        (item['is_limited']==true ? ' • ' + tr('محدود','Limited') : '') +
                        (item['stock_limit']!=null ? ' • ' + tr('المخزون ','Stock ')+(item['stock_sold']??0).toString()+'/'+item['stock_limit'].toString() : ''),
                        style: const TextStyle(color: _muted)),
                      trailing: canManage ? IconButton(icon: const Icon(Icons.edit,color:_gold),onPressed:()=>editStoreItem(item)) : null,
                    ),
                  )),
                  const SizedBox(height: 18),
                  Text(tr('طرق الدفع لشحن العملات','Coin payment methods'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
                  if(canManage)Align(alignment:AlignmentDirectional.centerStart,child:FilledButton.icon(onPressed:()=>editPaymentMethod(),icon:const Icon(Icons.add),label:Text(tr('إضافة طريقة دفع','Add payment method')))),
                  ...paymentMethods.map((m)=>Card(color:_panel,child:ListTile(
                   title:Text((m['method_name']??'').toString()),
                   subtitle:Text((m['account_label']??'').toString()+' • '+(m['account_value']??'').toString()+' • '+(m['is_active']==true?tr('فعالة','Active'):tr('متوقفة','Inactive')),style:const TextStyle(color:_muted)),
                   trailing:canManage?IconButton(icon:const Icon(Icons.edit,color:_gold),onPressed:()=>editPaymentMethod(m)):null,
                  ))),
                  const SizedBox(height:18),
                  Text(tr('طلبات شحن العملات','Coin top-up requests'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
                  if(coinRequests.isEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(tr('لا توجد طلبات شحن.','No coin top-up requests.'))),
                  ...coinRequests.map((r)=>Card(color:_panel,child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                   Text('${r['coin_amount']} 💎 • \$${(r['price_usd'] as num).toStringAsFixed(2)} • ${r['package_code']}',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                   Text('UID: ${r['user_id']} • ${r['status']}',style:const TextStyle(color:_muted,fontSize:10)),
                   if((r['transfer_reference']??'').toString().isNotEmpty)Text(tr('رقم الحوالة: ','Transfer ref: ')+(r['transfer_reference']).toString(),style:const TextStyle(color:_muted,fontSize:11)),
                   Row(children:[
                    TextButton.icon(onPressed:()=>previewCoinProof(r),icon:const Icon(Icons.image_search,color:_gold),label:Text(tr('عرض الإثبات','View proof'))),
                    const Spacer(),
                    if(canManage&&r['status']=='pending')IconButton(onPressed:()=>reviewCoinRequest(r,false),icon:const Icon(Icons.close,color:Colors.redAccent),tooltip:tr('رفض','Reject')),
                    if(canManage&&r['status']=='pending')IconButton(onPressed:()=>reviewCoinRequest(r,true),icon:const Icon(Icons.check_circle,color:Colors.greenAccent),tooltip:tr('موافقة وإضافة العملات','Approve and credit')),
                   ]),
                   if((r['review_note']??'').toString().isNotEmpty)Text((r['review_note']).toString(),style:const TextStyle(color:_muted,fontSize:11)),
                  ])))),
                  const SizedBox(height:18),
                  Text(tr('البلاغات', 'Reports'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  if (reports.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(tr('لا توجد بلاغات.', 'No reports.')),
                    ),
                  ...reports.map((r) => Card(
                        color: _panel,
                        child: ListTile(
                          title: Text((r['reason'] ?? '').toString()),
                          subtitle: Text((r['status'] ?? 'open').toString(), style: const TextStyle(color: _muted)),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) => changeReport(r, v),
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'reviewing', child: Text(tr('قيد المراجعة', 'Reviewing'))),
                              PopupMenuItem(value: 'resolved', child: Text(tr('تم الحل', 'Resolved'))),
                              PopupMenuItem(value: 'dismissed', child: Text(tr('رفض البلاغ', 'Dismiss'))),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
      ),
    );
  }

}
class NotificationsScreen extends StatefulWidget{
 const NotificationsScreen({super.key,required this.english});final bool english;
 @override State<NotificationsScreen> createState()=>_NotificationsScreenState();
}
class _NotificationsScreenState extends State<NotificationsScreen>{
 List<Map<String,dynamic>> rows=[];bool loading=true;final Set<String> _updating= <String>{};int _loadGeneration=0;
 String tr(String a,String b)=>widget.english?b:a;
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  final generation=++_loadGeneration;
  if(mounted)setState(()=>loading=true);
  try{
   final user=Supabase.instance.client.auth.currentUser;
   if(user==null)throw StateError('No active session');
   final r=await Supabase.instance.client.from('notifications').select('id,title,body,notification_type,is_read,created_at').eq('user_id',user.id).order('created_at',ascending:false).limit(100);
   if(mounted&&generation==_loadGeneration)setState(()=>rows=List<Map<String,dynamic>>.from(r));
  }catch(e){
   if(mounted&&generation==_loadGeneration)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحميل الإشعارات. تحقق من الاتصال وحاول مجدداً.','Could not load notifications. Check your connection and try again.'))));
   debugPrint('Notifications load failed: $e');
  }finally{if(mounted&&generation==_loadGeneration)setState(()=>loading=false);}
 }
 Future<void> markRead(Map<String,dynamic> n)async{
  final id=n['id']?.toString();if(id==null||id.isEmpty||n['is_read']==true||!_updating.add(id))return;
  try{
   await Supabase.instance.client.from('notifications').update({'is_read':true}).eq('id',id);
   if(mounted)setState(()=>n['is_read']=true);
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحديث الإشعار. حاول مرة أخرى.','Could not update notification. Please try again.'))));
   debugPrint('Mark notification read failed: $e');
  }finally{_updating.remove(id);}
 }
 @override Widget build(BuildContext context)=>Directionality(
  textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
  child:Scaffold(
   backgroundColor:const Color(0xFF090316),
   appBar:AppBar(
    backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,elevation:0,
    title:Text(tr('الإشعارات','Notifications'),style:const TextStyle(fontWeight:FontWeight.w900)),
    actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh_rounded,color:_gold))],
   ),
   body:Container(
    decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),Color(0xFF090316)],stops:[0,.42,1])),
    child:loading
      ?const Center(child:CircularProgressIndicator(color:_gold))
      :rows.isEmpty
        ?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
          Container(width:76,height:76,decoration:BoxDecoration(shape:BoxShape.circle,color:_purple.withOpacity(.16),border:Border.all(color:const Color(0x887C3AED)),boxShadow:[BoxShadow(color:_purple.withOpacity(.2),blurRadius:20)]),child:const Icon(Icons.notifications_none_rounded,size:36,color:_gold)),
          const SizedBox(height:12),
          Text(tr('لا توجد إشعارات حالياً.','No notifications yet.'),style:const TextStyle(color:Colors.white70)),
        ]))
        :ListView.separated(
          padding:const EdgeInsets.fromLTRB(14,14,14,24),itemCount:rows.length,separatorBuilder:(_,__)=>const SizedBox(height:9),
          itemBuilder:(context,index){
           final n=rows[index];final read=n['is_read']==true;final type=n['notification_type']?.toString();
           final icon=type=='gift'?Icons.card_giftcard_rounded:type=='follow'?Icons.person_add_alt_1_rounded:type=='message'?Icons.mark_chat_unread_rounded:Icons.notifications_active_rounded;
           final created=DateTime.tryParse(n['created_at']?.toString()??'')?.toLocal();
           final stamp=created==null?'': '${created.year}/${created.month.toString().padLeft(2,'0')}/${created.day.toString().padLeft(2,'0')}  ${created.hour.toString().padLeft(2,'0')}:${created.minute.toString().padLeft(2,'0')}';
           return Material(color:Colors.transparent,child:InkWell(
            borderRadius:BorderRadius.circular(18),onTap:()=>markRead(n),
            child:Container(
             padding:const EdgeInsets.all(13),
             decoration:BoxDecoration(
              gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:read?[const Color(0xD9170A2E),const Color(0xF20D061B)]:[const Color(0xF02B1252),const Color(0xF20D061B)]),
              borderRadius:BorderRadius.circular(18),
              border:Border.all(color:read?const Color(0x557C3AED):const Color(0xB8C084FC),width:read?1:1.2),
              boxShadow:[BoxShadow(color:_purple.withOpacity(read ? 0.10 : 0.20),blurRadius:14)],
             ),
             child:Row(children:[
              Container(width:46,height:46,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:const Color(0xFFF59E0B).withOpacity(.18),blurRadius:12)]),child:Icon(icon,color:const Color(0xFF24160A),size:22)),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
               Row(children:[
                Expanded(child:Text((n['title']??'').toString(),style:TextStyle(color:Colors.white,fontSize:13,fontWeight:read?FontWeight.w600:FontWeight.w900))),
                if(!read)Container(width:7,height:7,decoration:const BoxDecoration(shape:BoxShape.circle,color:_gold)),
               ]),
               const SizedBox(height:4),
               Text((n['body']??'').toString(),style:const TextStyle(color:Color(0xFFC8B9DF),fontSize:11),maxLines:3,overflow:TextOverflow.ellipsis),
               if(stamp.isNotEmpty)Padding(padding:const EdgeInsets.only(top:5),child:Text(stamp,style:const TextStyle(color:Color(0xFF9B86BC),fontSize:9))),
              ])),
             ]),
            ),
           ));
          },
         ),
   ),
  ),
 );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.english});
  final bool english;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final name = TextEditingController();
  final bio = TextEditingController();
  bool loading = true, saving = false, uploadingAvatar = false, uploadingCover = false;
  String? avatarUrl, coverUrl;

  String tr(String ar, String en) => widget.english ? en : ar;
  void notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      final row = await Supabase.instance.client.from('profiles')
        .select('display_name,bio,avatar_url,cover_url').eq('id', user.id).single();
      if (!mounted) return;
      name.text = (row['display_name'] ?? '').toString();
      bio.text = (row['bio'] ?? '').toString();
      setState(() {
        avatarUrl = row['avatar_url']?.toString();
        coverUrl = row['cover_url']?.toString();
      });
    } catch (e) {
      debugPrint('Profile editor load failed: $e');
      notice(tr('تعذر تحميل بيانات الملف الشخصي. حاول تحديث الصفحة.','Could not load profile details. Please try again.'));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> pickAvatar() async {
    if (uploadingAvatar || saving) return;
    setState(() => uploadingAvatar = true);
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('اختيار من المعرض','Choose from gallery')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          ListTile(leading: const Icon(Icons.photo_camera_outlined),
            title: Text(tr('التقاط صورة بالكاميرا','Take a photo')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        ])),
      );
      if (source == null || !mounted) return;
      final image = await ImagePicker().pickImage(source: source, imageQuality: 88, maxWidth: 1200);
      if (image == null || !mounted) return;
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      final path = user.id + '/avatar-' + DateTime.now().millisecondsSinceEpoch.toString() + '.jpg';
      await Supabase.instance.client.storage.from('avatars')
        .upload(path, File(image.path), fileOptions: const FileOptions(upsert: true));
      final url = Supabase.instance.client.storage.from('avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'avatar_url': url}).eq('id', user.id);
      if (mounted) {
        setState(() => avatarUrl = url);
        notice(tr('تم تحديث الصورة الشخصية.','Profile photo updated.'));
      }
    } catch (e) {
      debugPrint('Avatar upload failed: $e');
      notice(tr('تعذر رفع الصورة. تحقق من الاتصال وحاول مرة ثانية.','Could not upload the photo. Check your connection and try again.'));
    } finally {
      if (mounted) setState(() => uploadingAvatar = false);
    }
  }

  Future<void> pickCover() async {
    if (uploadingCover || saving) return;
    setState(() => uploadingCover = true);
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1800);
      if (image == null || !mounted) return;
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      final path = user.id + '/cover-' + DateTime.now().millisecondsSinceEpoch.toString() + '.jpg';
      await Supabase.instance.client.storage.from('covers')
        .upload(path, File(image.path), fileOptions: const FileOptions(upsert: true));
      final url = Supabase.instance.client.storage.from('covers').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'cover_url': url}).eq('id', user.id);
      if (mounted) {
        setState(() => coverUrl = url);
        notice(tr('تم تحديث غلاف الملف الشخصي.','Profile cover updated.'));
      }
    } catch (e) {
      debugPrint('Cover upload failed: $e');
      notice(tr('تعذر رفع الغلاف. تحقق من الاتصال وحاول مرة ثانية.','Could not upload the cover. Check your connection and try again.'));
    } finally {
      if (mounted) setState(() => uploadingCover = false);
    }
  }

  Future<void> save() async {
    final displayName = name.text.trim();
    if (displayName.length < 2 || displayName.length > 40) {
      notice(tr('الاسم لازم يكون بين حرفين و40 حرفاً.','Name must be between 2 and 40 characters.'));
      return;
    }
    if (bio.text.trim().length > 300 || saving || uploadingAvatar || uploadingCover) return;
    setState(() => saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw StateError('No active session');
      await Supabase.instance.client.from('profiles').update({
        'display_name': displayName,
        'bio': bio.text.trim(),
      }).eq('id', user.id);
      if (mounted) {
        notice(tr('تم حفظ الملف الشخصي.','Profile saved.'));
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('Profile save failed: $e');
      notice(tr('تعذر حفظ التغييرات. حاول مرة أخرى.','Could not save your changes. Please try again.'));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
    child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(tr('تعديل الملف الشخصي','Edit profile'))),
      body: loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(padding: const EdgeInsets.all(18), children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _gold.withOpacity(.55)),
              boxShadow: [BoxShadow(color: _purple.withOpacity(.12), blurRadius: 18)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Stack(children: [
                SizedBox(
                  height: 158, width: double.infinity,
                  child: coverUrl != null && coverUrl!.isNotEmpty
                    ? Image.network(coverUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _coverPlaceholder())
                    : _coverPlaceholder(),
                ),
                PositionedDirectional(end: 10, bottom: 10,
                  child: FilledButton.tonalIcon(
                    onPressed: uploadingCover || saving ? null : pickCover,
                    icon: uploadingCover
                      ? const SizedBox(width: 16,height: 16,child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wallpaper_rounded),
                    label: Text(tr('تغيير الغلاف','Change cover')),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          Center(child: Stack(children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _gold, width: 2),
                boxShadow: [BoxShadow(color: _purple.withOpacity(.22), blurRadius: 18)]),
              child: CircleAvatar(
                radius: 52,
                backgroundColor: _panel,
                backgroundImage: avatarUrl != null && avatarUrl!.isNotEmpty ? NetworkImage(avatarUrl!) : null,
                onBackgroundImageError: (_, __) {},
                child: avatarUrl == null || avatarUrl!.isEmpty
                  ? const Icon(Icons.person_rounded, size: 48, color: _gold) : null,
              ),
            ),
            Positioned(bottom: 0, right: 0, child: IconButton.filled(
              onPressed: uploadingAvatar || saving ? null : pickAvatar,
              icon: uploadingAvatar
                ? const SizedBox(width: 18,height: 18,child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.camera_alt_rounded),
            )),
          ])),
          const SizedBox(height: 22),
          TextField(controller: name, maxLength: 40, textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: tr('الاسم الظاهر','Display name'), prefixIcon: const Icon(Icons.badge_outlined))),
          const SizedBox(height: 14),
          TextField(controller: bio, maxLength: 300, maxLines: 4,
            decoration: InputDecoration(labelText: tr('السيرة الذاتية','Bio'), alignLabelWithHint: true, prefixIcon: const Icon(Icons.notes_rounded))),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: saving || uploadingAvatar || uploadingCover ? null : save,
            icon: saving ? const SizedBox(width: 18,height: 18,child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_rounded),
            label: Text(tr('حفظ التغييرات','Save changes')),
          ),
        ]),
    ),
  );

  Widget _coverPlaceholder() => Container(
    decoration: const BoxDecoration(gradient: LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF55217B), Color(0xFF15151D)],
    )),
    alignment: Alignment.center,
    child: const Icon(Icons.image_outlined, size: 42, color: Colors.white70),
  );
}

class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key, required this.english});
  final bool english;
  @override State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen> {
  bool loading = true, applying = false, walletUnavailable = false;
  int balance = 0, vipLevel = 1;
  String selected = 'frames';
  String profileFrame = 'default', roomBackground = 'aurora', micFrame = 'default';
  String? ownedRoomId, avatarUrl;
  Set<String> ownedAssetCodes = <String>{};
  List<Map<String,dynamic>> transactions = [], gifts = [];
  String tr(String a, String b) => widget.english ? b : a;

  static const _categories = <Map<String,String>>[
    {'id':'frames','ar':'إطارات الصور','en':'Avatar frames'},
    {'id':'badges','ar':'الشارات والمستويات','en':'Badges & levels'},
    {'id':'rooms','ar':'زخارف الغرف','en':'Room themes'},
    {'id':'posts','ar':'خلفيات المنشورات','en':'Post backgrounds'},
    {'id':'gifts','ar':'الهدايا','en':'Gifts'},
  ];

  static const List<Map<String,dynamic>> _visualAssets = [
    {'id':'royal_gold','category':'frames','name':'الإطار الملكي','en':'Royal Gold','desc':'إطار ذهبي حول صورتك الشخصية','enDesc':'A royal gold frame around your profile photo','applyType':'profile_frame','applyValue':'gold','icon':Icons.workspace_premium_rounded,'colors':[Color(0xFFFFE7A3),Color(0xFF8A5415),Color(0xFFFFD978)]},
    {'id':'amethyst','category':'frames','name':'إطار الجمشت','en':'Amethyst Frame','desc':'إطار بنفسجي مرصّع','enDesc':'A jeweled amethyst profile ring','applyType':'profile_frame','applyValue':'purple','icon':Icons.diamond_rounded,'colors':[Color(0xFFD8B8FF),Color(0xFF54258A),Color(0xFF9D6BDB)]},
    {'id':'ice_blue','category':'frames','name':'إطار الجليد','en':'Ice Blue','desc':'إطار فضي بلمعة زرقاء','enDesc':'Silver frame with an icy blue shine','applyType':'profile_frame','applyValue':'diamond','icon':Icons.ac_unit_rounded,'colors':[Color(0xFFE5F6FF),Color(0xFF286A9B),Color(0xFF8AD8FF)]},
    {'id':'vip_crown','category':'badges','name':'شارة التاج','en':'Crown Badge','desc':'تظهر الشارة وفق مستوى VIP الفعلي لحسابك','enDesc':'Your badge reflects your real VIP level','icon':Icons.workspace_premium_rounded,'colors':[Color(0xFFFFE7A3),Color(0xFF9A6419),Color(0xFFFFD978)]},
    {'id':'diamond_vip','category':'badges','name':'شارة الألماس','en':'Diamond VIP','desc':'شارة مستويات VIP، وليست تفعيل شراء','enDesc':'VIP level insignia, not a purchasable activation','icon':Icons.diamond_rounded,'colors':[Color(0xFFE8F5FF),Color(0xFF426A9C),Color(0xFF9CE5FF)]},
    {'id':'aurora','category':'rooms','name':'الشفق القطبي','en':'Aurora','desc':'خلفية هادئة متدرجة للغرفة','enDesc':'A calm aurora room background','applyType':'room_background','applyValue':'aurora','icon':Icons.wb_twilight_rounded,'colors':[Color(0xFF247B83),Color(0xFF172A53),Color(0xFF31134B)]},
    {'id':'mountains','category':'rooms','name':'الجبال','en':'Mountains','desc':'مشهد جبلي هادئ','enDesc':'A calm mountain landscape','applyType':'room_background','applyValue':'mountains','icon':Icons.landscape_rounded,'colors':[Color(0xFF78909C),Color(0xFF31434E),Color(0xFF18232C)]},
    {'id':'night_sky','category':'rooms','name':'سماء الليل','en':'Night Sky','desc':'سماء ليلية عميقة','enDesc':'A deep night sky','applyType':'room_background','applyValue':'night_sky','icon':Icons.nights_stay_rounded,'colors':[Color(0xFF40527B),Color(0xFF17213D),Color(0xFF090F20)]},
    {'id':'ocean','category':'rooms','name':'المحيط','en':'Ocean','desc':'درجات زرقاء بحرية','enDesc':'Ocean blue tones','applyType':'room_background','applyValue':'ocean','icon':Icons.waves_rounded,'colors':[Color(0xFF36A6C7),Color(0xFF14516D),Color(0xFF09263D)]},
    {'id':'forest','category':'rooms','name':'الغابة','en':'Forest','desc':'خلفية خضراء طبيعية','enDesc':'A natural forest background','applyType':'room_background','applyValue':'forest','icon':Icons.forest_rounded,'colors':[Color(0xFF5E8B65),Color(0xFF244B39),Color(0xFF102B25)]},
    {'id':'desert','category':'rooms','name':'الصحراء','en':'Desert','desc':'ألوان رملية دافئة','enDesc':'Warm desert colors','applyType':'room_background','applyValue':'desert','icon':Icons.wb_sunny_rounded,'colors':[Color(0xFFD4A66B),Color(0xFF80502D),Color(0xFF39251C)]},
    {'id':'city','category':'rooms','name':'المدينة','en':'City','desc':'أضواء المدينة ليلاً','enDesc':'City lights at night','applyType':'room_background','applyValue':'city','icon':Icons.location_city_rounded,'colors':[Color(0xFF7E79A7),Color(0xFF34304D),Color(0xFF151322)]},
    {'id':'purple','category':'rooms','name':'ليلة بنفسجية','en':'Purple Night','desc':'خلفية ملكية بنفسجية','enDesc':'A royal purple backdrop','applyType':'room_background','applyValue':'purple','icon':Icons.nightlight_round,'colors':[Color(0xFF7139A6),Color(0xFF1A0C32),Color(0xFF090316)]},
    {'id':'lake','category':'rooms','name':'البحيرة','en':'Lake','desc':'انعكاسات مائية هادئة','enDesc':'Quiet water reflections','applyType':'room_background','applyValue':'lake','icon':Icons.water_rounded,'colors':[Color(0xFF7DA9A8),Color(0xFF355B66),Color(0xFF172E3C)]},
    {'id':'galaxy','category':'rooms','name':'المجرة','en':'Galaxy','desc':'مشهد فضائي عميق','enDesc':'A deep galaxy scene','applyType':'room_background','applyValue':'galaxy','icon':Icons.auto_awesome_rounded,'colors':[Color(0xFF7753B8),Color(0xFF2C1D5C),Color(0xFF0D0A24)]},
    {'id':'mic_gold','category':'rooms','name':'إطار مايك ذهبي','en':'Gold Mic Frame','desc':'إطار ذهبي لمقاعد المايك في غرفتك','enDesc':'Gold microphone-seat frame for your room','applyType':'mic_frame','applyValue':'gold','icon':Icons.mic_rounded,'colors':[Color(0xFFFFE7A3),Color(0xFF8A5415),Color(0xFFFFD978)]},
    {'id':'mic_purple','category':'rooms','name':'إطار مايك بنفسجي','en':'Purple Mic Frame','desc':'إطار بنفسجي لمقاعد المايك في غرفتك','enDesc':'Purple microphone-seat frame for your room','applyType':'mic_frame','applyValue':'purple','icon':Icons.mic_rounded,'colors':[Color(0xFFD8B8FF),Color(0xFF54258A),Color(0xFF9D6BDB)]},
    {'id':'mic_diamond','category':'rooms','name':'إطار مايك ألماسي','en':'Diamond Mic Frame','desc':'إطار ألماسي لمقاعد المايك في غرفتك','enDesc':'Diamond microphone-seat frame for your room','applyType':'mic_frame','applyValue':'diamond','icon':Icons.diamond_rounded,'colors':[Color(0xFFE5F6FF),Color(0xFF286A9B),Color(0xFF8AD8FF)]},
    {'id':'gold_post','category':'posts','name':'لمسة ذهبية','en':'Golden Touch','desc':'خلفية ذهبية أنيقة لمنشورك القادم','enDesc':'An elegant gold background for your next post','applyType':'post_background','applyValue':'gold_post','icon':Icons.auto_awesome_rounded,'colors':[Color(0xFF8B672A),Color(0xFF2D1B27),Color(0xFF100B1C)]},
    {'id':'purple_post','category':'posts','name':'ليلكي','en':'Lilac','desc':'خلفية بنفسجية ناعمة لمنشورك القادم','enDesc':'A soft lilac background for your next post','applyType':'post_background','applyValue':'purple_post','icon':Icons.palette_rounded,'colors':[Color(0xFF9867C5),Color(0xFF42245F),Color(0xFF160D26)]},
  ];

  @override void initState() { super.initState(); load(); }

  Future<void> load() async {
    if (mounted) setState(() => loading = true);
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    var nextBalance = 0, nextVip = 1;
    var nextFrame = 'default', nextBackground = 'aurora', nextMicFrame = 'default';
    String? nextRoomId, nextAvatarUrl;
    var nextWalletUnavailable = false;
    var nextTransactions = <Map<String,dynamic>>[];
    var nextGifts = <Map<String,dynamic>>[];
    var nextOwnedAssetCodes = <String>{};
    if (uid != null) {
      try {
        final p = await db.from('profiles').select('profile_frame,vip_level,avatar_url').eq('id', uid).single();
        nextFrame = (p['profile_frame'] ?? 'default').toString();
        nextVip = (p['vip_level'] as num?)?.toInt() ?? 1;
        nextAvatarUrl = p['avatar_url']?.toString();
      } catch (e) { debugPrint('Asset profile load: $e'); }
      try {
        final room = await db.from('rooms').select('id,background_key,mic_frame').eq('owner_id', uid).maybeSingle();
        if (room != null) {
          nextRoomId = room['id']?.toString();
          nextBackground = (room['background_key'] ?? 'aurora').toString();
          nextMicFrame = (room['mic_frame'] ?? 'default').toString();
        }
      } catch (e) { debugPrint('Asset room load: $e'); }
      try {
        final w = await db.from('wallet_accounts').select('balance').eq('user_id', uid).maybeSingle();
        nextBalance = (w?['balance'] as num?)?.toInt() ?? 0;
      } catch (e) { nextWalletUnavailable = true; debugPrint('Asset wallet load: $e'); }
      try {
        final rows = await db.from('wallet_transactions').select('amount,transaction_type,description,created_at').eq('user_id', uid).order('created_at', ascending: false).limit(30);
        nextTransactions = List<Map<String,dynamic>>.from(rows);
      } catch (e) { debugPrint('Asset transactions load: $e'); }
      try {
        final inventoryRows = await db.from('user_inventory').select('item_id').eq('user_id', uid);
        final itemIds = List<Map<String,dynamic>>.from(inventoryRows).map((row)=>row['item_id'].toString()).toList();
        if (itemIds.isNotEmpty) {
          final items = await db.from('store_items').select('item_code').inFilter('id', itemIds);
          nextOwnedAssetCodes = List<Map<String,dynamic>>.from(items).map((row)=>row['item_code'].toString()).toSet();
        }
      } catch (e) { debugPrint('Asset inventory load: $e'); }

    }
    try {
      final rows = await db.from('gifts').select('id,name,coin_price,image_url').eq('is_active', true).order('sort_order');
      nextGifts = List<Map<String,dynamic>>.from(rows);
    } catch (e) { debugPrint('Asset gifts load: $e'); }
    if (!mounted) return;
    setState(() {
      balance = nextBalance; vipLevel = nextVip; profileFrame = nextFrame;
      roomBackground = nextBackground; micFrame = nextMicFrame; ownedRoomId = nextRoomId; avatarUrl = nextAvatarUrl;
      walletUnavailable = nextWalletUnavailable; transactions = nextTransactions; gifts = nextGifts; ownedAssetCodes = nextOwnedAssetCodes;
      loading = false;
    });
  }

  List<Map<String,dynamic>> get visibleAssets {
    if (selected == 'gifts') {
      return gifts.map((g) => <String,dynamic>{
        'id':g['id'], 'category':'gifts', 'name':g['name'], 'en':g['name'],
        'desc':tr('هدية من كتالوج Alfredo','Gift from the Alfredo catalog'),
        'enDesc':'Gift from the Alfredo catalog', 'icon':Icons.card_giftcard_rounded, 'imageUrl':g['image_url'],
        'colors':[const Color(0xFFFFD978),const Color(0xFF7A3F8C),const Color(0xFF32105F)],
        'price':g['coin_price'],
      }).toList();
    }
    return _visualAssets.where((a) => a['category'] == selected).toList();
  }

  bool isOwned(Map<String,dynamic> asset) => ownedAssetCodes.contains(asset['id']?.toString());
  bool isActive(Map<String,dynamic> asset) {
    final type = asset['applyType']?.toString(), value = asset['applyValue']?.toString();
    if (type == 'profile_frame') return profileFrame == value;
    if (type == 'room_background') return roomBackground == value;
    if (type == 'mic_frame') return micFrame == value;
    return false;
  }

  Future<void> applyAsset(Map<String,dynamic> asset, BuildContext sheetContext) async {
    final type = asset['applyType']?.toString();
    final value = asset['applyValue']?.toString();
    if (type == null || value == null) return;
    if (!isOwned(asset) && !isActive(asset)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('هذا العنصر غير مملوك. اشتره من المتجر أولاً.','You do not own this item yet. Purchase it from the store first.'))));
      return;
    }
    if (type == 'post_background') {
      Navigator.pop(sheetContext);
      await Navigator.push(context, MaterialPageRoute(builder: (_) => CreatePostScreen(english: widget.english, initialBackground: value)));
      return;
    }
    if ((type == 'room_background' || type == 'mic_frame') && ownedRoomId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('لازم تكون مالك غرفة حتى تطبق هذا العنصر.','You need to own a room to apply this item.'))));
      return;
    }
    if (applying) return;
    setState(() => applying = true);
    try {
      final db = Supabase.instance.client;
      final uid = db.auth.currentUser!.id;
      if (type == 'profile_frame') {
        await db.from('profiles').update({'profile_frame': value}).eq('id', uid);
        if (mounted) setState(() => profileFrame = value);
      } else if (type == 'room_background') {
        await db.from('rooms').update({'background_key': value}).eq('id', ownedRoomId!).eq('owner_id', uid);
        if (mounted) setState(() => roomBackground = value);
      } else if (type == 'mic_frame') {
        await db.from('rooms').update({'mic_frame': value}).eq('id', ownedRoomId!).eq('owner_id', uid);
        if (mounted) setState(() => micFrame = value);
      }
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم تطبيق العنصر وحفظه.','Item applied and saved.'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تعذر تطبيق العنصر: ', 'Could not apply item: ') + e.toString())));
    } finally {
      if (mounted) setState(() => applying = false);
    }
  }

  void previewAsset(Map<String,dynamic> asset) {
    final colors = (asset['colors'] as List).cast<Color>();
    final type = asset['applyType']?.toString();
    final canApply = type != null && (isOwned(asset) || isActive(asset)) && (type == 'profile_frame' || type == 'post_background' || ownedRoomId != null);
    showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20,20,20,26),
          decoration: const BoxDecoration(color: Color(0xFF170A2E), borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width:46,height:4,decoration:BoxDecoration(color:Colors.white24,borderRadius:BorderRadius.circular(8))),
            const SizedBox(height:18),
            Container(width:116,height:116,decoration:BoxDecoration(
              shape:BoxShape.circle,gradient:LinearGradient(colors:colors,begin:Alignment.topLeft,end:Alignment.bottomRight),
              border:Border.all(color:_gold,width:2),boxShadow:[BoxShadow(color:colors.first.withOpacity(.35),blurRadius:24)],
            ),child:asset['imageUrl']!=null&&asset['imageUrl'].toString().isNotEmpty
              ?ClipOval(child:Image.network(asset['imageUrl'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(asset['icon'] as IconData,color:Colors.white,size:52)))
              :asset['category']=='frames'
                ?RoyalAvatarFrame(size:92,showCrown:false,accent:colors.first,child:CircleAvatar(backgroundColor:const Color(0xFF34204A),backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?const Icon(Icons.person,color:Colors.white,size:38):null))
                :Icon(asset['icon'] as IconData,color:Colors.white,size:52)),
            const SizedBox(height:15),
            Text(widget.english ? asset['en'].toString() : asset['name'].toString(),style:const TextStyle(color:_gold,fontSize:19,fontWeight:FontWeight.w900)),
            const SizedBox(height:7),
            Text(widget.english ? asset['enDesc'].toString() : asset['desc'].toString(),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70)),
            if(asset['price']!=null) Padding(padding:const EdgeInsets.only(top:10),child:Text(asset['price'].toString()+' '+tr('عملة','coins'),style:const TextStyle(color:_gold,fontWeight:FontWeight.bold))),
            if(asset['category']=='badges') Padding(padding:const EdgeInsets.only(top:10),child:Text('VIP ' + vipLevel.toString(),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900))),
            if(type!=null && !isOwned(asset) && !isActive(asset)) Padding(padding:const EdgeInsets.only(top:10),child:Text(tr('هذا العنصر غير مملوك. اشتره من المتجر أولاً.','This item is not owned. Purchase it from the store first.'),style:const TextStyle(color:Colors.orangeAccent,fontSize:11))),
            if(type=='room_background' && ownedRoomId==null) Padding(padding:const EdgeInsets.only(top:10),child:Text(tr('تحتاج إلى امتلاك غرفة لتطبيق الخلفية.','You need to own a room to apply this background.'),style:const TextStyle(color:Colors.white54,fontSize:11))),
            const SizedBox(height:16),
            if (canApply) SizedBox(width:double.infinity,child:FilledButton.icon(
              onPressed: applying ? null : () => applyAsset(asset, ctx),
              icon: Icon(isActive(asset)?Icons.check_circle:Icons.auto_awesome_rounded),
              label: Text(isActive(asset)?tr('مُطبق حالياً','Currently applied'):type=='post_background'?tr('استخدمها بمنشور','Use in a post'):tr('تطبيق وحفظ','Apply and save')),
              style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24123B)),
            )),
            if (!canApply) Text(tr('هذه معاينة فقط. الشارات تعتمد على مستوى VIP الحقيقي، والهدايا تُرسل من داخل الغرفة.','Preview only. Badges follow your real VIP level, and gifts are sent from inside a room.'),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white54,fontSize:11,height:1.5)),
            const SizedBox(height:8),
            OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق المعاينة','Close preview'))),
          ]),
        ),
      ),
    );
  }

  Widget assetCard(Map<String,dynamic> asset) {
    final colors = (asset['colors'] as List).cast<Color>();
    final active = isActive(asset);
    return InkWell(
      onTap:()=>previewAsset(asset),borderRadius:BorderRadius.circular(18),
      child:Container(
        padding:const EdgeInsets.all(11),
        decoration:BoxDecoration(color:const Color(0xFF1A0D2D),borderRadius:BorderRadius.circular(18),border:Border.all(color:active?_gold:_gold.withOpacity(.22),width:active?1.7:1)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Container(width:double.infinity,decoration:BoxDecoration(
            borderRadius:BorderRadius.circular(13),gradient:LinearGradient(colors:colors,begin:Alignment.topLeft,end:Alignment.bottomRight),
          ),child:Stack(children:[
            PositionedDirectional(top:8,end:8,child:Icon(active?Icons.check_circle:Icons.auto_awesome_rounded,color:Colors.white.withOpacity(.8),size:17)),
            Center(child:asset['imageUrl']!=null&&asset['imageUrl'].toString().isNotEmpty
              ?ClipRRect(borderRadius:BorderRadius.circular(13),child:Image.network(asset['imageUrl'].toString(),width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(asset['icon'] as IconData,color:Colors.white,size:37)))
              :asset['category']=='frames'
                ?RoyalAvatarFrame(size:58,showCrown:false,accent:colors.first,child:CircleAvatar(backgroundColor:const Color(0xFF34204A),backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?const Icon(Icons.person,color:Colors.white,size:25):null))
                :Icon(asset['icon'] as IconData,color:Colors.white,size:37)),
          ]))),
          const SizedBox(height:9),
          Text(widget.english?asset['en'].toString():asset['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:11)),
          const SizedBox(height:4),
          Row(children:[
            Expanded(child:Text(active?tr('مُطبق','Applied'):asset['price']!=null?asset['price'].toString()+' 💎':asset['applyType']!=null?(isOwned(asset)?tr('مملوك','Owned'):tr('مغلق','Locked')):tr('معاينة','Preview'),style:TextStyle(color:active?_gold:isOwned(asset)?Colors.greenAccent:Colors.white70,fontSize:10,fontWeight:FontWeight.bold))),
            const Icon(Icons.visibility_outlined,color:_gold,size:15),
          ]),
        ]),
      ),
    );
  }

  @override Widget build(BuildContext context) => Directionality(
    textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
    child:Scaffold(
      backgroundColor:const Color(0xFF090316),
      appBar:AppBar(backgroundColor:const Color(0xFF170A2E),title:Text(tr('مكتبة ممتلكاتي','My Asset Library')),actions:[IconButton(onPressed:loading?null:load,icon:const Icon(Icons.refresh_rounded))]),
      body:loading?const Center(child:CircularProgressIndicator(color:_gold)):ListView(padding:const EdgeInsets.all(16),children:[
        Container(
          padding:const EdgeInsets.all(18),
          decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF60458F),Color(0xFF202A49),Color(0xFF170A2E)]),border:Border.all(color:_gold.withOpacity(.45))),
          child:Row(children:[
            const Icon(Icons.diamond_rounded,color:_gold,size:34),const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(tr('رصيد العملات','Coin balance'),style:const TextStyle(color:Colors.white70,fontSize:11)),
              const SizedBox(height:4),Text(walletUnavailable?tr('غير متاح حالياً','Unavailable'):balance.toString(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w900,color:_gold)),
            ])),
            FilledButton.icon(
              onPressed:()=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('الرصيد يضيفه الأدمن حالياً. الدفع الحقيقي مؤجل.','The admin currently grants wallet credit. Real payments are deferred.')))),
              icon:const Icon(Icons.add_card_rounded,size:17),label:Text(tr('شحن','Top up')),
              style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24123B)),
            ),
          ]),
        ),
        const SizedBox(height:20),
        Text(tr('استكشف مكتبة Alfredo','Explore the Alfredo library'),style:const TextStyle(color:_gold,fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:5),
        Text(tr('طبّق إطار ملفك، وخلفية غرفتك وإطار المايك، أو اختر خلفية لمنشورك القادم.','Apply your profile frame, room background and mic frame, or choose a background for your next post.'),style:const TextStyle(color:Colors.white60,fontSize:11,height:1.5)),
        const SizedBox(height:14),
        SizedBox(height:40,child:ListView(scrollDirection:Axis.horizontal,children:_categories.map((cat)=>Padding(
          padding:const EdgeInsetsDirectional.only(end:7),
          child:ChoiceChip(
            label:Text(widget.english?cat['en']!:cat['ar']!),selected:selected==cat['id'],
            onSelected:(_)=>setState(()=>selected=cat['id']!),
            selectedColor:_gold,backgroundColor:const Color(0xFF24123B),
            labelStyle:TextStyle(color:selected==cat['id']?const Color(0xFF24123B):Colors.white70,fontSize:10,fontWeight:FontWeight.bold),
            side:BorderSide(color:selected==cat['id']?_gold:Colors.white24),
          ),
        )).toList())),
        const SizedBox(height:13),
        if(visibleAssets.isEmpty)Padding(padding:const EdgeInsets.all(24),child:Center(child:Text(tr('ماكو عناصر بهذا القسم حالياً.','No items in this category yet.'),style:const TextStyle(color:Colors.white60))))
        else GridView.builder(
          shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:visibleAssets.length,
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,mainAxisSpacing:11,crossAxisSpacing:11,childAspectRatio:.88),
          itemBuilder:(context,index)=>assetCard(visibleAssets[index]),
        ),
        const SizedBox(height:22),
        Text(tr('سجل العمليات','Transaction history'),style:const TextStyle(color:_gold,fontSize:17,fontWeight:FontWeight.w900)),
        if(transactions.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(tr('لا توجد عمليات مسجلة حالياً.','No transactions recorded yet.'),style:const TextStyle(color:Colors.white54)))
        else ...transactions.map((t){
          final amount=(t['amount'] as num?)??0;
          return ListTile(
            contentPadding:EdgeInsets.zero,
            leading:Icon(amount>0?Icons.south_west_rounded:Icons.north_east_rounded,color:amount>0?Colors.greenAccent:AlfredoTokens.errorDark),
            title:Text((t['description']??t['transaction_type']??'').toString(),style:const TextStyle(color:Colors.white,fontSize:12)),
            trailing:Text((amount>0?'+':'')+amount.toString(),style:const TextStyle(color:_gold,fontWeight:FontWeight.bold)),
          );
        }),
      ]),
    ),
  );
}

class SettingsScreen extends StatefulWidget{
 const SettingsScreen({super.key,required this.english});final bool english;
 @override State<SettingsScreen> createState()=>_SettingsScreenState();
}
class _SettingsScreenState extends State<SettingsScreen>{
 String theme='dark';bool english=false,saving=false,notifications=true,sounds=true,showOnline=true,privateProfile=false;
 String tr(String a,String b)=>english?b:a;
 @override void initState(){super.initState();english=widget.english;load();}
 Future<void> load()async{try{final p=await Supabase.instance.client.from('profiles').select('theme_mode,app_language,notifications_enabled,sound_effects_enabled,show_online_status,private_profile').eq('id',Supabase.instance.client.auth.currentUser!.id).single();if(mounted)setState((){theme=p['theme_mode']??'dark';english=p['app_language']=='en';notifications=p['notifications_enabled']!=false;sounds=p['sound_effects_enabled']!=false;showOnline=p['show_online_status']!=false;privateProfile=p['private_profile']==true;});}catch(_){}}
 Future<void> save()async{setState(()=>saving=true);try{await AppDataService.instance.updatePreferences(theme:theme,language:english?'en':'ar');await Supabase.instance.client.from('profiles').update({'notifications_enabled':notifications,'sound_effects_enabled':sounds,'show_online_status':showOnline,'private_profile':privateProfile}).eq('id',Supabase.instance.client.auth.currentUser!.id);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;if(mounted)Navigator.pop(context,english);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>saving=false);}}
 @override Widget build(BuildContext context)=>Directionality(textDirection:english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('الإعدادات','Settings'))),body:ListView(padding:const EdgeInsets.all(18),children:[Text(tr('المظهر','Appearance'),style:const TextStyle(fontWeight:FontWeight.bold)),RadioListTile<String>(value:'dark',groupValue:theme,title:Text(tr('الوضع الداكن','Dark mode')),onChanged:(v){setState(()=>theme=v!);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;}),RadioListTile<String>(value:'light',groupValue:theme,title:Text(tr('الوضع الفاتح','Light mode')),onChanged:(v){setState(()=>theme=v!);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;}),RadioListTile<String>(value:'system',groupValue:theme,title:Text(tr('حسب الجهاز','System default')),onChanged:(v){setState(()=>theme=v!);appThemeMode.value=theme=='light'?ThemeMode.light:theme=='system'?ThemeMode.system:ThemeMode.dark;}),const Divider(),Text(tr('اللغة','Language'),style:const TextStyle(fontWeight:FontWeight.bold)),SwitchListTile(value:english,onChanged:(v)=>setState(()=>english=v),title:Text(english?'English':'العربية')),const Divider(),Text(tr('الخصوصية والإشعارات','Privacy and notifications'),style:const TextStyle(fontWeight:FontWeight.bold)),SwitchListTile(value:notifications,onChanged:(v)=>setState(()=>notifications=v),title:Text(tr('الإشعارات','Notifications'))),SwitchListTile(value:sounds,onChanged:(v)=>setState(()=>sounds=v),title:Text(tr('المؤثرات الصوتية','Sound effects'))),SwitchListTile(value:showOnline,onChanged:(v)=>setState(()=>showOnline=v),title:Text(tr('إظهار حالة الاتصال','Show online status'))),SwitchListTile(value:privateProfile,onChanged:(v)=>setState(()=>privateProfile=v),title:Text(tr('حساب خاص','Private profile'))),FilledButton(onPressed:saving?null:save,child:Text(tr('حفظ الإعدادات','Save settings')))])));
}

class StoreScreen extends StatefulWidget {
 const StoreScreen({super.key,required this.english});
 final bool english;
 @override State<StoreScreen> createState()=>_StoreScreenState();
}
class _StoreScreenState extends State<StoreScreen>{
 List<Map<String,dynamic>> gifts=[],storeItems=[],coinPackages=[],paymentMethods=[],paymentRequests=[];
 bool loading=true,buying=false,walletUnavailable=false,submittingPayment=false;
 int walletBalance=0;
 Set<String> ownedItemIds=<String>{};
 Map<String,String> equippedSlots=<String,String>{};
 String query='';
 String category='all';
 String tr(String a,String b)=>widget.english?b:a;
 static const _storeCategories=<Map<String,String>>[
  {'id':'all','ar':'الكل','en':'All'},
  {'id':'profile_frame','ar':'إطارات الصور','en':'Profile frames'},
  {'id':'room_background','ar':'خلفيات الغرف','en':'Room backgrounds'},
  {'id':'mic_frame','ar':'إطارات المايك','en':'Mic frames'},
  {'id':'post_background','ar':'خلفيات المنشورات','en':'Post backgrounds'},
  {'id':'animated_profile_frame','ar':'إطارات متحركة','en':'Animated frames'},
  {'id':'entrance_effect','ar':'الدخوليات الأسطورية','en':'Legendary entrances'},
  {'id':'animated_name','ar':'الأسماء المتحركة','en':'Animated names'},
  {'id':'identity_card','ar':'بطاقات الهوية','en':'Identity cards'},
  {'id':'animated_room_background','ar':'خلفيات رومات متحركة','en':'Animated room themes'},
  {'id':'achievement_badge','ar':'شارات الإنجاز','en':'Achievement badges'},
  {'id':'mic_effect','ar':'مؤثرات المايك','en':'Mic effects'},
  {'id':'seasonal_item','ar':'الموسميات المحدودة','en':'Seasonal limited items'},
  {'id':'royal_bundle','ar':'المجموعات الملكية','en':'Royal bundles'},
  {'id':'seasonal_gift','ar':'الهدايا الموسمية','en':'Seasonal gifts'},
 ];
 String itemName(Map<String,dynamic> item){final englishName=(item['name_en']??'').toString().trim();return widget.english&&englishName.isNotEmpty?englishName:item['name'].toString();}

 @override void initState(){super.initState();load();}
 Future<void> load()async{
  if(mounted)setState(()=>loading=true);
  final db=Supabase.instance.client;
  try{
   final rows=await db.from('gifts').select('id,name,coin_price,is_active,sort_order,is_seasonal,starts_at,ends_at,rarity,animation_key').eq('is_active',true).order('sort_order');
   if(mounted)setState(()=>gifts=List<Map<String,dynamic>>.from(rows));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر تحميل كتالوج الهدايا.','Could not load the gift catalog.'))));
  }
  try{
   final rows=await db.from('store_items').select('id,item_code,category,name,name_en,asset_key,coin_price,description,description_en,rarity,animation_key,is_limited,starts_at,ends_at,stock_limit,stock_sold,campaign_key').eq('is_active',true).order('sort_order');
   final available=List<Map<String,dynamic>>.from(rows).where((x)=>(x['coin_price'] as num?)!=null&&((x['coin_price'] as num).toInt()>0)).toList();
   if(mounted)setState(()=>storeItems=available);
  }catch(e){debugPrint('Store items load: $e');}
  try{
   final packages=await db.from('coin_packages').select('id,package_code,price_usd,coin_amount,sort_order').eq('is_active',true).order('sort_order');
   final methods=await db.from('coin_payment_methods').select('id,method_name,instructions,account_label,account_value').eq('is_active',true).order('sort_order');
   final uid=db.auth.currentUser?.id;
   final requests=uid==null?[]:await db.from('coin_payment_requests').select('id,package_code,price_usd,coin_amount,status,review_note,created_at').eq('user_id',uid).order('created_at',ascending:false).limit(20);
   if(mounted)setState((){
    coinPackages=List<Map<String,dynamic>>.from(packages);
    paymentMethods=List<Map<String,dynamic>>.from(methods);
    paymentRequests=List<Map<String,dynamic>>.from(requests);
   });
  }catch(e){debugPrint('Coin top-up catalog load: $e');}
  try{
   final uid=db.auth.currentUser?.id;
   if(uid!=null){
    final wallet=await db.from('wallet_accounts').select('balance').eq('user_id',uid).maybeSingle();
    final inventory=await db.from('user_inventory').select('item_id').eq('user_id',uid);
    if(mounted)setState((){
     walletBalance=(wallet?['balance'] as num?)?.toInt()??0;
     walletUnavailable=false;
     ownedItemIds=List<Map<String,dynamic>>.from(inventory).map((x)=>x['item_id'].toString()).toSet();
    });
    final loadout=await db.from('user_cosmetic_loadout').select('slot,item_id').eq('user_id',uid);
    if(mounted)setState(()=>equippedSlots={for(final row in List<Map<String,dynamic>>.from(loadout)) row['slot'].toString():row['item_id'].toString()});
    final ownedIds=List<Map<String,dynamic>>.from(inventory).map((x)=>x['item_id'].toString()).toList();
    if(ownedIds.isNotEmpty){
     final ownedRows=await db.from('store_items').select('id,item_code,category,name,name_en,asset_key,coin_price,description,description_en,rarity,animation_key,is_limited,starts_at,ends_at,stock_limit,stock_sold,campaign_key').inFilter('id',ownedIds);
     if(mounted)setState((){
      final merged=<String,Map<String,dynamic>>{for(final row in storeItems)row['id'].toString():row};
      for(final row in List<Map<String,dynamic>>.from(ownedRows)){merged[row['id'].toString()]=row;}
      storeItems=merged.values.toList();
     });
    }
   }
  }catch(e){walletUnavailable=true;debugPrint('Store wallet/inventory load: $e');}
  if(mounted)setState(()=>loading=false);
 }
 List<Map<String,dynamic>> get visibleGifts=>gifts.where((g){
  final now=DateTime.now().toUtc();
  final start=DateTime.tryParse(g['starts_at']?.toString()??'');
  final end=DateTime.tryParse(g['ends_at']?.toString()??'');
  final inWindow=(start==null||!now.isBefore(start))&&(end==null||now.isBefore(end));
  return inWindow&&g['name'].toString().toLowerCase().contains(query.trim().toLowerCase());
 }).toList();
 List<Map<String,dynamic>> get visibleStoreItems=>storeItems.where((x){
  final now=DateTime.now().toUtc();
  final start=DateTime.tryParse(x['starts_at']?.toString()??'');
  final end=DateTime.tryParse(x['ends_at']?.toString()??'');
  final inWindow=(start==null||!now.isBefore(start))&&(end==null||now.isBefore(end));
  final owned=ownedItemIds.contains(x['id'].toString());
  return (owned||inWindow)&&(category=='all'||x['category']==category)&&
   (x['name'].toString().toLowerCase().contains(query.trim().toLowerCase())||(x['name_en']??'').toString().toLowerCase().contains(query.trim().toLowerCase()));
 }).toList();
 String? itemSlot(Map<String,dynamic> item)=>switch(item['category']){
  'profile_frame'||'animated_profile_frame'=>'profile_frame',
  'animated_name'=>'animated_name',
  'identity_card'=>'identity_card',
  'achievement_badge'=>'achievement_badge',
  _=>null,
 };
 Future<void> equipItem(Map<String,dynamic> item)async{
  final slot=itemSlot(item);if(slot==null)return;
  try{
   await Supabase.instance.client.rpc('equip_store_item',params:{'p_item_id':item['id'],'p_slot':slot});
   if(mounted)setState(()=>equippedSlots[slot]=item['id'].toString());
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم تفعيل العنصر.','Cosmetic equipped.'))));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }
 Future<void> requestCoinPackage(Map<String,dynamic> package)async{
  if(submittingPayment)return;
  if(paymentMethods.isEmpty){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('طرق الدفع غير مضافة حالياً. راجع الإدارة لاحقاً.','Payment methods are not configured yet. Please check back later.'))));return;}
  final reference=TextEditingController();
  Map<String,dynamic> method=paymentMethods.first;
  XFile? proof;
  final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
   backgroundColor:const Color(0xFF1A0D2D),title:Text(tr('طلب شحن العملات','Coin top-up request'),style:const TextStyle(color:Colors.white)),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text('${package['coin_amount']} ${tr('عملة','coins')}  •  \$${(package['price_usd'] as num).toStringAsFixed(2)}',style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),
    const SizedBox(height:12),
    DropdownButtonFormField<String>(value:method['id'].toString(),decoration:InputDecoration(labelText:tr('طريقة الدفع','Payment method')),items:paymentMethods.map((m)=>DropdownMenuItem(value:m['id'].toString(),child:Text(m['method_name'].toString()))).toList(),onChanged:(v){if(v!=null)setDialogState(()=>method=paymentMethods.firstWhere((m)=>m['id'].toString()==v));}),
    const SizedBox(height:10),
    Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF2A1744),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(method['account_label']?.toString()??'',style:const TextStyle(color:_gold,fontWeight:FontWeight.bold)),
     SelectableText(method['account_value']?.toString()??'',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
     const SizedBox(height:6),Text(method['instructions']?.toString()??'',style:const TextStyle(color:Colors.white70,height:1.45)),
    ])),
    const SizedBox(height:10),TextField(controller:reference,style:const TextStyle(color:Colors.white),decoration:InputDecoration(labelText:tr('رقم الحوالة (اختياري)','Transfer reference (optional)'))),
    const SizedBox(height:10),
    OutlinedButton.icon(onPressed:()async{final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1800);if(picked!=null)setDialogState(()=>proof=picked);},icon:const Icon(Icons.upload_file_rounded),label:Text(proof==null?tr('إرفاق صورة إثبات الدفع','Attach payment proof'):proof!.name)),
    if(proof!=null)Text(tr('تم اختيار صورة الإثبات.','Proof image selected.'),style:const TextStyle(color:Colors.greenAccent,fontSize:11)),
    const SizedBox(height:5),Text(tr('لا ترسل الطلب قبل إتمام التحويل وإرفاق الإثبات.','Submit only after completing the transfer and attaching proof.'),style:const TextStyle(color:Colors.white60,fontSize:10)),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:proof==null?null:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(tr('إرسال للمراجعة','Submit for review')))],
  )));
  if(confirmed!=true||proof==null){reference.dispose();return;}
  setState(()=>submittingPayment=true);
  String? uploadedPath;
  try{
   final user=Supabase.instance.client.auth.currentUser;if(user==null)throw StateError('No active session');
   final extension=proof!.name.toLowerCase().endsWith('.png')?'png':proof!.name.toLowerCase().endsWith('.webp')?'webp':'jpg';
   final mime=extension=='png'?'image/png':extension=='webp'?'image/webp':'image/jpeg';
   uploadedPath='${user.id}/coin-proof-${DateTime.now().microsecondsSinceEpoch}.$extension';
   await Supabase.instance.client.storage.from('coin-payment-proofs').upload(uploadedPath,File(proof!.path),fileOptions:FileOptions(contentType:mime,upsert:false));
   await Supabase.instance.client.rpc('submit_coin_payment_request',params:{'p_package_id':package['id'],'p_payment_method_id':method['id'],'p_proof_path':uploadedPath,'p_transfer_reference':reference.text.trim()});
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('وصل طلبك للإدارة. العملات تُضاف بعد الموافقة.','Your request was sent to admin. Coins are credited after approval.'))));
  }catch(e){
   if(uploadedPath!=null){try{await Supabase.instance.client.storage.from('coin-payment-proofs').remove([uploadedPath]);}catch(_){}}
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تعذر إرسال الطلب: ','Could not submit request: ')+e.toString())));
  }
  finally{reference.dispose();if(mounted)setState(()=>submittingPayment=false);}
 }
 Future<void> purchaseItem(Map<String,dynamic> item)async{
  if(buying||ownedItemIds.contains(item['id'].toString()))return;
  final price=(item['coin_price'] as num).toInt();
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
   backgroundColor:const Color(0xFF1A0D2D),
   title:Text(tr('تأكيد الشراء','Confirm purchase'),style:const TextStyle(color:Colors.white)),
   content:Text(tr('شراء ','Buy ')+itemName(item)+'؟ '+price.toString()+' '+tr('عملة','coins'),style:const TextStyle(color:Colors.white70)),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(tr('شراء','Buy')))],
  ));
  if(ok!=true)return;
  setState(()=>buying=true);
  try{
   final advanced=<String>{'animated_profile_frame','entrance_effect','animated_name','identity_card','animated_room_background','achievement_badge','mic_effect','seasonal_item','royal_bundle','seasonal_gift'}.contains(item['category']);
   await Supabase.instance.client.rpc(advanced?'purchase_advanced_store_item':'purchase_store_item',params:{'p_item_id':item['id']});
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم الشراء وإضافة العنصر إلى مكتبتك.','Purchase complete. The item is now in your library.'))));
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().contains('Insufficient balance')?tr('رصيدك غير كافٍ.','Insufficient balance.'):e.toString())));
  }finally{if(mounted)setState(()=>buying=false);}
 }
 void previewStoreItem(Map<String,dynamic> item){
  final category=item['category']?.toString()??'';
  final icon=switch(category){
   'animated_profile_frame'=>Icons.auto_awesome_rounded,
   'entrance_effect'=>Icons.bolt_rounded,
   'animated_name'=>Icons.text_fields_rounded,
   'identity_card'=>Icons.badge_rounded,
   'animated_room_background'=>Icons.motion_photos_on_rounded,
   'achievement_badge'=>Icons.military_tech_rounded,
   'mic_effect'||'mic_frame'=>Icons.mic_rounded,
   'seasonal_item'||'seasonal_gift'=>Icons.redeem_rounded,
   'royal_bundle'=>Icons.workspace_premium_rounded,
   'profile_frame'=>Icons.account_circle_rounded,
   'room_background'=>Icons.wallpaper_rounded,
   _=>Icons.palette_rounded,
  };
  final owned=ownedItemIds.contains(item['id'].toString());
  final slot=itemSlot(item);
  showModalBottomSheet<void>(context:context,isScrollControlled:true,backgroundColor:Colors.transparent,builder:(ctx)=>Directionality(
   textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
   child:Container(
    padding:const EdgeInsets.fromLTRB(20,20,20,28),
    decoration:const BoxDecoration(
     gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF35105F),Color(0xFF170A2E),Color(0xFF090316)]),
     borderRadius:BorderRadius.vertical(top:Radius.circular(28)),
     border:Border(top:BorderSide(color:Color(0xFFC084FC),width:1.2)),
    ),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
     Container(width:48,height:4,decoration:BoxDecoration(color:const Color(0xFFB58CFF),borderRadius:BorderRadius.circular(8))),
     const SizedBox(height:18),
     Container(width:82,height:82,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.24),blurRadius:20)]),child:Icon(icon,size:40,color:const Color(0xFF24160A))),
     const SizedBox(height:12),
     Text(itemName(item),style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900),textAlign:TextAlign.center),
     const SizedBox(height:7),
     Text((widget.english?item['description_en']:item['description'])?.toString()??'',style:const TextStyle(color:Colors.white70,height:1.5),textAlign:TextAlign.center),
     const SizedBox(height:10),
     Wrap(alignment:WrapAlignment.center,spacing:8,runSpacing:8,children:[
      Chip(label:Text((item['rarity']??'common').toString()),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold)),
      if(item['is_limited']==true)Chip(label:Text(tr('عنصر محدود','Limited item')),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold)),
      if(item['stock_limit']!=null)Chip(label:Text(tr('المخزون ','Stock ')+(((item['stock_limit'] as num).toInt()-(item['stock_sold'] as num? ?? 0).toInt()).clamp(0,999999)).toString()),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold)),
     ]),
     if(slot==null&&<String>{'entrance_effect','room_background','animated_room_background','mic_frame','mic_effect'}.contains(category))
      Padding(padding:const EdgeInsets.only(top:8),child:Text(tr('بعد الشراء، تقدر تختار هذا التأثير من إعدادات الروم.','After purchase, choose this effect from the room settings.'),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white60,fontSize:11))),
     const SizedBox(height:8),
     Text(item['coin_price'].toString()+' '+tr('عملة','coins'),style:const TextStyle(color:_gold,fontSize:17,fontWeight:FontWeight.w900)),
     const SizedBox(height:16),
     SizedBox(width:double.infinity,child:owned
      ?(slot==null
       ?OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('مملوك بالفعل','Already owned')))
       :FilledButton(onPressed:equippedSlots[slot]==item['id'].toString()?null:(){Navigator.pop(ctx);equipItem(item);},style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(equippedSlots[slot]==item['id'].toString()?tr('مفعّل حالياً','Currently equipped'):tr('تفعيل العنصر','Equip item'))))
      :FilledButton(onPressed:buying||walletUnavailable||walletBalance<(item['coin_price'] as num).toInt()?null:(){Navigator.pop(ctx);purchaseItem(item);},style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A)),child:Text(tr('شراء العنصر','Purchase item')))),
     const SizedBox(height:8),
     TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close'),style:const TextStyle(color:Colors.white70))),
    ]),
   ),
  ));
 }
 void openGift(Map<String,dynamic> gift){
  showModalBottomSheet<void>(context:context,backgroundColor:Colors.transparent,isScrollControlled:true,builder:(ctx)=>Directionality(
   textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
   child:Container(
    padding:const EdgeInsets.fromLTRB(20,18,20,26),
    decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF35105F),Color(0xFF170A2E),Color(0xFF090316)]),borderRadius:BorderRadius.vertical(top:Radius.circular(28)),border:Border(top:BorderSide(color:Color(0xFFC084FC),width:1.2))),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
     Container(width:46,height:4,decoration:BoxDecoration(color:const Color(0xFFB58CFF),borderRadius:BorderRadius.circular(8))),
     const SizedBox(height:18),
     Container(width:76,height:76,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.25),blurRadius:20)]),child:const Icon(Icons.card_giftcard_rounded,size:38,color:Color(0xFF24160A))),
     const SizedBox(height:12),
     Text(gift['name'].toString(),style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900)),
     if(gift['is_seasonal']==true)Padding(padding:const EdgeInsets.only(top:7),child:Chip(label:Text(tr('هدية موسمية','Seasonal gift')),backgroundColor:const Color(0xFF3A2057),labelStyle:const TextStyle(color:_gold))),
     const SizedBox(height:6),
     Text('${gift['coin_price']} ${tr('عملة','coins')}',style:const TextStyle(color:_gold,fontWeight:FontWeight.w800)),
     const SizedBox(height:12),
     Text(tr('تقدر ترسل هذه الهدية إلى أحد أعضاء المجتمع من داخل الغرفة الصوتية.','You can send this gift to a community member from inside a voice room.'),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70,height:1.5)),
     const SizedBox(height:18),
     SizedBox(width:double.infinity,child:FilledButton(onPressed:()=>Navigator.pop(ctx),style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),padding:const EdgeInsets.symmetric(vertical:14)),child:Text(tr('تمام','Got it'),style:const TextStyle(fontWeight:FontWeight.w900)))),
    ]),
   ),
  ));
 }
 @override Widget build(BuildContext context){
  final shown=visibleGifts;
  return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
   backgroundColor:const Color(0xFF090316),
   appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:Colors.white,elevation:0,title:Text(tr('متجر Alfredo','Alfredo Store'),style:const TextStyle(fontWeight:FontWeight.w900)),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh_rounded,color:_gold))]),
   body:Container(
    decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),Color(0xFF090316)],stops:[0,.42,1])),
    child:RefreshIndicator(color:_gold,onRefresh:load,child:ListView(
     padding:const EdgeInsets.fromLTRB(16,14,16,28),
     children:[
      Container(
       padding:const EdgeInsets.all(18),
       decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF54208B),Color(0xFF210B42),Color(0xFF10051F)]),borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0xB8C084FC)),boxShadow:[BoxShadow(color:_purple.withOpacity(.25),blurRadius:22)]),
       child:Row(children:[
        Container(width:62,height:62,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.3),blurRadius:16)]),child:const Icon(Icons.workspace_premium_rounded,size:34,color:Color(0xFF24160A))),
        const SizedBox(width:13),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         Text(tr('ارتقِ بعالمك','Upgrade your world'),style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w900)),
         const SizedBox(height:4),
         Text(tr('مستويات VIP ومكافآت حصرية','VIP levels and exclusive rewards'),style:const TextStyle(color:Color(0xFFE9D5FF),fontSize:11)),
         const SizedBox(height:10),
         Align(alignment:AlignmentDirectional.centerStart,child:FilledButton(
          onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>VipScreen(english:widget.english))),
          style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A),padding:const EdgeInsets.symmetric(horizontal:17,vertical:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
          child:Text(tr('استكشف VIP','Explore VIP'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:11)),
         )),
        ])),
       ]),
      ),
      const SizedBox(height:22),
      Container(
       padding:const EdgeInsets.all(16),
       decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF32105F),Color(0xFF180A2D)]),borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0x88C084FC))),
       child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[const Icon(Icons.account_balance_wallet_rounded,color:_gold),const SizedBox(width:8),Expanded(child:Text(tr('شحن رصيد العملات','Top up coin wallet'),style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w900)))]),
        const SizedBox(height:5),Text(tr('اختر الباقة، حوّل المبلغ، وأرسل الإثبات. الإدارة تراجع الطلب وتضيف العملات بعد الموافقة.','Choose a package, transfer the amount, and submit proof. Admin reviews and credits coins after approval.'),style:const TextStyle(color:Colors.white70,fontSize:11,height:1.45)),
        const SizedBox(height:12),
        if(coinPackages.isEmpty)Text(tr('باقات الشحن غير متاحة حالياً.','Coin packages are not available right now.'),style:const TextStyle(color:Colors.white60,fontSize:11))
        else Wrap(spacing:8,runSpacing:8,children:coinPackages.map((p)=>SizedBox(width:MediaQuery.of(context).size.width*.39,child:OutlinedButton(
         onPressed:submittingPayment?null:()=>requestCoinPackage(p),
         style:OutlinedButton.styleFrom(side:const BorderSide(color:_gold),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:10)),
         child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(p['package_code']=='legend_1300k')Text(tr('أفضل قيمة','BEST VALUE'),style:const TextStyle(color:Colors.greenAccent,fontSize:8,fontWeight:FontWeight.w900)),
          Text('${p['coin_amount']} 💎',style:const TextStyle(color:_gold,fontWeight:FontWeight.w900,fontSize:12)),
          Text('USD '+(p['price_usd'] as num).toStringAsFixed(2),style:const TextStyle(fontSize:10)),
         ]),
        ))).toList()),
        if(submittingPayment)const Padding(padding:EdgeInsets.only(top:8),child:LinearProgressIndicator(color:_gold,backgroundColor:Colors.white12)),
        if(paymentRequests.isNotEmpty)...[
         const SizedBox(height:14),Text(tr('طلبات الشحن السابقة','Recent top-up requests'),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
         ...paymentRequests.take(5).map((r)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,
          leading:Icon(r['status']=='approved'?Icons.check_circle:r['status']=='rejected'?Icons.cancel_outlined:Icons.hourglass_top_rounded,color:r['status']=='approved'?Colors.greenAccent:r['status']=='rejected'?Colors.redAccent:_gold),
          title:Text('${r['coin_amount']} 💎 • \$${(r['price_usd'] as num).toStringAsFixed(2)}',style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.bold)),
          subtitle:Text((r['status']=='approved'?tr('تمت الموافقة','Approved'):r['status']=='rejected'?tr('مرفوض: ','Rejected: ')+(r['review_note']??'').toString():tr('قيد مراجعة الإدارة','Pending admin review')),style:const TextStyle(color:Colors.white60,fontSize:10)),
         )),
        ],
       ]),
      ),
      const SizedBox(height:22),
      Row(children:[Expanded(child:Text(tr('كتالوج الهدايا','Gift catalog'),style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w900))),Text('${gifts.length} ${tr('هدية متاحة','available gifts')}',style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:10))]),
      const SizedBox(height:12),
      TextField(
       onChanged:(v)=>setState(()=>query=v),
       style:const TextStyle(color:Colors.white),
       decoration:InputDecoration(
        hintText:tr('ابحث عن هدية...','Search gifts...'),hintStyle:const TextStyle(color:Color(0xFFAA98C8)),
        prefixIcon:const Icon(Icons.search_rounded,color:_gold),filled:true,fillColor:const Color(0xD9170A2E),
        contentPadding:const EdgeInsets.symmetric(vertical:13),
        enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:const BorderSide(color:Color(0x887C3AED))),
        focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:const BorderSide(color:_gold,width:1.3)),
       ),
      ),
      const SizedBox(height:14),
      if(loading)const Padding(padding:EdgeInsets.all(30),child:Center(child:CircularProgressIndicator(color:_gold)))
      else if(shown.isEmpty)Padding(padding:const EdgeInsets.all(28),child:Center(child:Text(tr('ماكو هدايا مطابقة حالياً.','No matching gifts found.'),style:const TextStyle(color:Colors.white70))))
      else GridView.builder(
       shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:shown.length,
       gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:.78),
       itemBuilder:(context,index){
        final g=shown[index];
        return Material(color:Colors.transparent,child:InkWell(borderRadius:BorderRadius.circular(18),onTap:()=>openGift(g),child:Ink(
         decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xE6291252),Color(0xF20D061B)]),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x887C3AED)),boxShadow:[BoxShadow(color:_purple.withOpacity(.16),blurRadius:13)]),
         child:Padding(padding:const EdgeInsets.all(9),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
          Container(width:48,height:48,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE79A),Color(0xFFF59E0B),Color(0xFFB7791F)]),boxShadow:[BoxShadow(color:_gold.withOpacity(.2),blurRadius:12)]),child:const Icon(Icons.card_giftcard_rounded,color:Color(0xFF24160A),size:24)),
          const SizedBox(height:9),
          Text(g['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w800)),
          if(g['is_seasonal']==true)Text(tr('موسمية','Seasonal'),style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:8,fontWeight:FontWeight.w800)),
          const SizedBox(height:5),
          Text('${g['coin_price']} ${tr('عملة','coins')}',maxLines:1,style:const TextStyle(color:_gold,fontSize:9,fontWeight:FontWeight.w800)),
          const SizedBox(height:7),
          Text(tr('تفاصيل','Details'),style:const TextStyle(color:Color(0xFFD8B4FE),fontSize:9,fontWeight:FontWeight.w700)),
         ])),
        )));
       },
      ),
      const SizedBox(height:20),
      Row(children:[
       Expanded(child:Text(tr('الإطارات والزخارف','Frames & room cosmetics'),style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w900))),
       Text(tr('رصيدك: ','Balance: ')+walletBalance.toString()+' 💎',style:const TextStyle(color:_gold,fontSize:11,fontWeight:FontWeight.w900)),
      ]),
      const SizedBox(height:10),
      SizedBox(height:38,child:ListView(scrollDirection:Axis.horizontal,children:_storeCategories.map((cat)=>Padding(
       padding:const EdgeInsetsDirectional.only(end:7),
       child:ChoiceChip(
        label:Text(widget.english?cat['en']!:cat['ar']!),
        selected:category==cat['id'],
        onSelected:(_)=>setState(()=>category=cat['id']!),
        selectedColor:_gold,
        backgroundColor:const Color(0xFF24123B),
        side:BorderSide(color:category==cat['id']?_gold:Colors.white24),
        labelStyle:TextStyle(color:category==cat['id']?const Color(0xFF24123B):Colors.white70,fontSize:10,fontWeight:FontWeight.bold),
       ),
      )).toList())),
      const SizedBox(height:10),
      if(walletUnavailable)
       Padding(padding:const EdgeInsets.only(bottom:10),child:Text(tr('تعذر قراءة المحفظة. حدّث الصفحة قبل الشراء.','Wallet could not be read. Refresh before purchasing.'),style:const TextStyle(color:Colors.orangeAccent,fontSize:11)))
      else if(visibleStoreItems.isEmpty)
       Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xD9170A2E),borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0x557C3AED))),child:Text(tr('العناصر تظهر هنا بعد أن تحدد الإدارة أسعارها وتفعّلها.','Items appear here after the admin sets prices and activates them.'),style:const TextStyle(color:Colors.white60,fontSize:11,height:1.5)))
      else
       ...visibleStoreItems.map((item){
        final stockLimit=(item['stock_limit'] as num?)?.toInt();
        final stockSold=(item['stock_sold'] as num?)?.toInt()??0;
        final soldOut=stockLimit!=null&&stockSold>=stockLimit;
        final icon=switch(item['category']){
         'profile_frame'=>Icons.account_circle_rounded,
         'room_background'=>Icons.wallpaper_rounded,
         'mic_frame'||'mic_effect'=>Icons.mic_rounded,
         'animated_profile_frame'=>Icons.auto_awesome_rounded,
         'entrance_effect'=>Icons.bolt_rounded,
         'animated_name'=>Icons.text_fields_rounded,
         'identity_card'=>Icons.badge_rounded,
         'animated_room_background'=>Icons.motion_photos_on_rounded,
         'achievement_badge'=>Icons.military_tech_rounded,
         'seasonal_item'=>Icons.calendar_month_rounded,
         'seasonal_gift'=>Icons.redeem_rounded,
         'royal_bundle'=>Icons.workspace_premium_rounded,
         _=>Icons.palette_rounded,
        };
        return Card(
         color:const Color(0xD9170A2E),
         shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15),side:const BorderSide(color:Color(0x557C3AED))),
         child:ListTile(
          onTap:()=>previewStoreItem(item),
          leading:Container(width:42,height:42,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFF54208B),Color(0xFF210B42)]),border:Border.all(color:_gold.withOpacity(.6))),child:Icon(icon,color:_gold)),
          title:Text(itemName(item),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:12)),
          subtitle:Text([
            item['coin_price'].toString()+' '+tr('عملة','coins'),
            ((widget.english?item['description_en']:item['description'])??'').toString(),
            tr('الندرة: ','Rarity: ')+(item['rarity']??'common').toString(),
            item['is_limited']==true?tr('عنصر محدود','Limited item'):'',
            item['stock_limit']!=null?tr('المتبقي: ','Remaining: ')+(((item['stock_limit'] as num).toInt()-(item['stock_sold'] as num? ?? 0).toInt()).clamp(0,999999)).toString():'',
          ].where((v)=>v.trim().isNotEmpty).join(' • '),maxLines:3,overflow:TextOverflow.ellipsis,style:const TextStyle(color:_gold,fontSize:10,height:1.4)),
          trailing:ownedItemIds.contains(item['id'].toString())
           ?(itemSlot(item)==null
             ?Text(tr('مملوك','Owned'),style:const TextStyle(color:Colors.greenAccent,fontWeight:FontWeight.w900,fontSize:11))
             :TextButton(onPressed:equippedSlots[itemSlot(item)]==item['id'].toString()?null:()=>equipItem(item),child:Text(equippedSlots[itemSlot(item)]==item['id'].toString()?tr('مفعّل','Equipped'):tr('تفعيل','Equip'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900,fontSize:11))))
           :FilledButton(
            onPressed:buying||walletUnavailable||soldOut||walletBalance<(item['coin_price'] as num).toInt()?null:()=>purchaseItem(item),
            style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF24160A),disabledBackgroundColor:Colors.white12,disabledForegroundColor:Colors.white54,padding:const EdgeInsets.symmetric(horizontal:14,vertical:8)),
            child:Text(soldOut?tr('نفد المخزون','Sold out'):walletUnavailable?tr('غير متاح','Unavailable'):walletBalance<(item['coin_price'] as num).toInt()?tr('رصيد غير كافٍ','Low balance'):tr('شراء','Buy'),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:11)),
           ),
         ),
        );
       }),
      const SizedBox(height:16),
      Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xD9170A2E),borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0x557C3AED))),child:Row(children:[const Icon(Icons.info_outline_rounded,color:_gold,size:18),const SizedBox(width:9),Expanded(child:Text(tr('اشحن عبر طريقة الدفع التي تحددها الإدارة، وأرسل إثبات التحويل للمراجعة. تُضاف العملات بعد الموافقة. اشتراك VIP منفصل.','Use an admin-configured payment method and submit your transfer proof for review. Coins are credited after approval. VIP subscription is separate.'),style:const TextStyle(color:Colors.white60,fontSize:10,height:1.4)))])),
     ],
    )),
   ),
  ));
 }

}

class VipScreen extends StatefulWidget{
 const VipScreen({super.key,required this.english,this.showSupport=false});
 final bool english,showSupport;
 @override State<VipScreen> createState()=>_VipScreenState();
}
class _VipScreenState extends State<VipScreen>{
 Map<String,dynamic> progress={};bool loading=true;int selected=1;
 String tr(String a,String b)=>widget.english?b:a;
 static const gold=_gold,black=Color(0xFF090316);
 @override void initState(){super.initState();load();}
 Future<void> load()async{try{final p=await AppDataService.instance.fetchMyProgress();if(mounted)setState(() { progress=p; selected=((p['vip_level']??1) as num).toInt().clamp(1,10).toInt(); });}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>loading=false);}}
 List<Map<String,dynamic>> rewards()=>[
 {'icon':Icons.crop_free,'name':tr('إطار الصورة','Avatar frame'),'desc':tr('إطار شخصي حصري','Exclusive profile frame')},
 {'icon':Icons.verified,'name':tr('شعار بجانب الاسم','Name emblem'),'desc':tr('شارة تظهر في الرومات والدردشة','Badge in rooms and chat')},
 {'icon':Icons.auto_awesome,'name':tr('دخولية الروم','Room entrance'),'desc':tr('مؤثر بصري عند دخول الروم','Visual room entrance effect')},
 {'icon':Icons.mic,'name':tr('إطار المايك','Mic frame'),'desc':tr('تصميم خاص لمقعد المايك','Special mic seat design')},
 {'icon':Icons.workspace_premium,'name':tr('لقب حصري','Exclusive title'),'desc':tr('لقب مميز في الملف الشخصي','Profile title')},
 {'icon':Icons.card_giftcard,'name':tr('مؤثرات الهدايا','Gift effects'),'desc':tr('مؤثرات هدايا خاصة','Exclusive gift effects')},
 ];
 Widget art(Map<String,dynamic> r) {
    final colors = vipPalette(selected);
    return Container(
      height: 126, padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: colors,
        ),
        border: Border.all(color: const Color(0x99C084FC), width: 1.2),
        boxShadow:[BoxShadow(color:_purple.withOpacity(.22),blurRadius:16)],
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(
          painter: _VipOrnamentPainter(level: selected),
        )),
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withOpacity(.20),
              border: Border.all(color: colors.last.withOpacity(.85), width: 1.5),
            ),
            child: Icon(r['icon'] as IconData, size: 31, color: colors.last),
          ),
          const SizedBox(height: 5),
          Text('SVIP '+selected.toString().padLeft(2, '0'),
            style: TextStyle(color: colors.last, fontWeight: FontWeight.w900)),
          Text(tr('تصميم حصري للمستوى','Exclusive level artwork'),
            style: const TextStyle(color: Colors.white70, fontSize: 9)),
        ]),
      ]),
    );
  }

  Widget levelArtwork(int level) {
    final colors = vipPalette(level);
    const emblems = <IconData>[
      Icons.star, Icons.shield, Icons.military_tech, Icons.auto_awesome,
      Icons.diamond, Icons.workspace_premium, Icons.local_fire_department,
      Icons.bolt, Icons.verified, Icons.diamond,
    ];
    return Container(
      height: 154, margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: colors,
        ),
        border: Border.all(color: const Color(0xB8C084FC), width: 1.35),
        boxShadow:[BoxShadow(color:_purple.withOpacity(.26),blurRadius:24,spreadRadius:1)],
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(
          painter: _VipOrnamentPainter(level: level),
        )),
        Center(child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(emblems[level - 1], size: 48, color: colors.last),
            const SizedBox(height: 4),
            Text('SVIP '+level.toString().padLeft(2, '0'),
              style: TextStyle(
                color: colors.last, fontSize: 24, letterSpacing: 2,
                fontWeight: FontWeight.w900,
              )),
            Text(tr('شارة ومظهر خاص بهذا المستوى',
                'A distinct emblem for this level'),
              style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ],
        )),
      ]),
    );
  }

  List<Color> vipPalette(int level) {
    const palettes = <List<Color>>[
      [Color(0xFF667085), Color(0xFF222B3A), Color(0xFFE2E8F0)],
      [Color(0xFF167C9B), Color(0xFF082B4A), Color(0xFF7DE3FF)],
      [Color(0xFF167A63), Color(0xFF062F2A), Color(0xFF9AF2C9)],
      [Color(0xFF7650B8), Color(0xFF241047), Color(0xFFD8B8FF)],
      [Color(0xFF285CB8), Color(0xFF0A1D50), Color(0xFF9BC8FF)],
      [Color(0xFFB13B55), Color(0xFF470D24), Color(0xFFFFB4C4)],
      [Color(0xFFB58A24), Color(0xFF49300A), Color(0xFFFFE7A0)],
      [Color(0xFFB85D35), Color(0xFF4B1C12), Color(0xFFFFC49B)],
      [Color(0xFF8A8FA8), Color(0xFF27283D), Color(0xFFF0EEFF)],
      [Color(0xFFB58A24), Color(0xFF160E35), Color(0xFFFFF0B0)],
    ];
    return palettes[level.clamp(1, 10).toInt() - 1];
  }

  void preview(Map<String,dynamic> r,bool unlocked){showModalBottomSheet(context:context,backgroundColor:Colors.transparent,barrierColor:Colors.black.withOpacity(.72),shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(26))),builder:(ctx)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[Text(r['name'].toString(),style:const TextStyle(color:gold,fontSize:20,fontWeight:FontWeight.bold)),const SizedBox(height:14),SizedBox(width:190,child:art(r)),const SizedBox(height:12),Text(r['desc'].toString(),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70)),Text(unlocked?tr('مفتوح ضمن مستواك','Unlocked at your level'):tr('يفتح عند SVIP '+selected.toString(),'Unlocks at SVIP '+selected.toString()),style:const TextStyle(color:gold)),TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إغلاق','Close'),style:const TextStyle(color:gold)))]))));}
 @override Widget build(BuildContext context){
 final current=((progress['vip_level']??1) as num).toInt().clamp(1,10),points=((progress['vip_points']??0) as num).toInt(),active=progress['vip_subscription_active']==true;
 if(widget.showSupport)return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('مستوى الدعم','Support level'))),body:ListView(children:[ListTile(title:Text('Level '+(progress['support_level']??1).toString())),...List.generate(100,(i)=>ListTile(leading:const Icon(Icons.diamond,color:gold),title:Text(tr('مستوى الدعم ','Support level ')+(i+1).toString()),subtitle:Text((i*2500).toString()+' 💎')))])));
 return Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(backgroundColor:black,appBar:AppBar(backgroundColor:const Color(0xFF130629),foregroundColor:gold,title:Text(tr('نادي VIP الملكي','Royal VIP Club'))),body:loading?const Center(child:CircularProgressIndicator(color:gold)):Stack(children:[const Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xFF2E1065),Color(0xFF130629),black])))),ListView(padding:const EdgeInsets.all(16),children:[
 Center(child:Text('SVIP',style:TextStyle(color:gold,fontSize:28,fontWeight:FontWeight.w900,letterSpacing:3))),const SizedBox(height:12),
 levelArtwork(selected),
 SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,children:List.generate(10,(i){final n=10-i;return Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:ChoiceChip(label:Text('SVIP'+n.toString()),selected:selected==n,onSelected:(_)=>setState(()=>selected=n),selectedColor:gold,backgroundColor:const Color(0xD9170A2E),labelStyle:TextStyle(color:selected==n?black:Colors.white70),side:BorderSide(color:selected==n?gold:Colors.white24)));}))),
 const SizedBox(height:14),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF35105F),Color(0xFF170A2E),Color(0xFF090316)]),border:Border.all(color:gold)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('SVIP '+selected.toString(),style:const TextStyle(color:Color(0xFFFFE8A6),fontSize:25,fontWeight:FontWeight.w900)),Text(selected<=current?tr('هذا المستوى مفتوح لحسابك','This level is unlocked'):tr('شاهد مكافآت المستوى القادم','Preview the next level rewards'),style:const TextStyle(color:Colors.white70)),const SizedBox(height:10),Text(tr('نقاطك: ','Your points: ')+points.toString(),style:const TextStyle(color:gold)),const SizedBox(height:6),LinearProgressIndicator(value:selected<=current?1:((points-(selected-1)*10000)/10000).clamp(0.0,1.0),color:gold,backgroundColor:Colors.white24),Text(tr('المطلوب: ','Required: ')+(selected*10000).toString()+tr(' نقطة',' points'),style:const TextStyle(color:Colors.white60,fontSize:11))])),
 const SizedBox(height:20),Row(children:[Expanded(child:Text(tr('المكافآت الحصرية','Exclusive rewards'),style:const TextStyle(color:Color(0xFFFFE8A6),fontSize:19,fontWeight:FontWeight.bold))),Text(tr('اضغط لمعاينة التصميم','Tap to preview'),style:const TextStyle(color:Colors.white54,fontSize:10))]),const SizedBox(height:10),
 GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:.82,children:rewards().map((r){final unlocked=selected<=current;return InkWell(onTap:()=>preview(r,unlocked),child:Container(padding:const EdgeInsets.all(8),decoration:BoxDecoration(color:const Color(0xFF1B0609),borderRadius:BorderRadius.circular(15),border:Border.all(color:gold.withOpacity(.45))),child:Column(children:[Expanded(child:art(r)),const SizedBox(height:7),Text(r['name'].toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.bold)),Icon(unlocked?Icons.check_circle:Icons.lock_outline,color:unlocked?Colors.greenAccent:gold,size:15)])));}).toList()),
 const SizedBox(height:18),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFF1B0609),borderRadius:BorderRadius.circular(17),border:Border.all(color:gold)),child:Column(children:[Text(tr('اشتراك شهري 4.99 دولار','Monthly subscription \$4.99'),style:const TextStyle(color:gold,fontWeight:FontWeight.bold,fontSize:17)),Text(active?tr('اشتراكك فعال حالياً','Subscription active'):tr('اشترك لتفعيل امتيازات VIP','Subscribe to activate VIP'),style:const TextStyle(color:Colors.white70)),const SizedBox(height:8),FilledButton(onPressed:()=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('الدفع غير مفعّل بعد. لم يتم خصم أي مبلغ.','Payments are not enabled yet. No charge was made.')))),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:black),child:Text(tr('اشتراك وتفعيل الامتيازات','Subscribe and activate benefits')))])),
 Text(tr('مستواك الحالي VIP ','Your current VIP level ')+current.toString(),textAlign:TextAlign.center,style:const TextStyle(color:gold,fontWeight:FontWeight.bold))
 ] )])));
 }
}
class _VipOrnamentPainter extends CustomPainter {
  _VipOrnamentPainter({required this.level});
  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    const accents = <Color>[
      Color(0xFFE2E8F0), Color(0xFF7DE3FF), Color(0xFF9AF2C9),
      Color(0xFFD8B8FF), Color(0xFF9BC8FF), Color(0xFFFFB4C4),
      Color(0xFFFFE7A0), Color(0xFFFFC49B), Color(0xFFF0EEFF),
      Color(0xFFFFF0B0),
    ];
    final accent = accents[level.clamp(1, 10).toInt() - 1];
    final stroke = Paint()
      ..color = accent.withOpacity(.58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;
    final fill = Paint()..color = accent.withOpacity(.14);
    final rect = Rect.fromLTWH(7, 7, size.width - 14, size.height - 14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)), stroke,
    );
    final center = Offset(size.width / 2, size.height / 2);
    final radius = 38.0 + (level % 3) * 4;
    canvas.drawCircle(center, radius, stroke);
    canvas.drawCircle(center, radius - 7, stroke);
    for (var i = 0; i < 8; i++) {
      final angle = i * 3.141592653589793 / 4;
      final point = Offset(
        center.dx + radius * 1.12 * (i.isEven ? 1 : -1) * _cos(angle),
        center.dy + radius * 1.12 * _sin(angle),
      );
      canvas.drawCircle(point, 2.2, fill);
    }
    final diamond = Path()
      ..moveTo(center.dx, center.dy - 17)
      ..lineTo(center.dx + 13, center.dy)
      ..lineTo(center.dx, center.dy + 17)
      ..lineTo(center.dx - 13, center.dy)
      ..close();
    canvas.drawPath(diamond, stroke);
  }

  double _cos(double value) {
    const table = [1.0, .7071, 0.0, -.7071, -1.0, -.7071, 0.0, .7071];
    return table[((value / (3.141592653589793 / 4)).round()) % 8];
  }

  double _sin(double value) {
    const table = [0.0, .7071, 1.0, .7071, 0.0, -.7071, -1.0, -.7071];
    return table[((value / (3.141592653589793 / 4)).round()) % 8];
  }

  @override
  bool shouldRepaint(covariant _VipOrnamentPainter oldDelegate) =>
      oldDelegate.level != level;
}
