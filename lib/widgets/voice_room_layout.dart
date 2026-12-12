import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/app_theme.dart';
import 'royal_avatar_frame.dart';

const _backgrounds = <String, String>{
  'aurora':'https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=1200&q=85',
  'mountains':'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=1200&q=85',
  'night_sky':'https://images.unsplash.com/photo-1475274047050-1d0c0975c63e?w=1200&q=85',
  'ocean':'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?w=1200&q=85',
  'forest':'https://images.unsplash.com/photo-1448375240586-882707db888b?w=1200&q=85',
  'desert':'https://images.unsplash.com/photo-1509316785289-025f5b846b35?w=1200&q=85',
  'city':'https://images.unsplash.com/photo-1519608487953-e999c86e7455?w=1200&q=85',
  'purple':'https://images.unsplash.com/photo-1518837695005-2083093ee35b?w=1200&q=85',
  'lake':'https://images.unsplash.com/photo-1470770841072-f978cf4d019e?w=1200&q=85',
  'galaxy':'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?w=1200&q=85',
  'room_animated_aurora':'https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=1200&q=85',
  'room_animated_galaxy':'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?w=1200&q=85',
};

class VoiceRoomLayout extends StatefulWidget {
  const VoiceRoomLayout({
    super.key, required this.room, required this.members, required this.currentUserId,
    required this.messagesStream, required this.chatController, required this.activeSpeakerIds,
    required this.followerCount, required this.roomPoints, required this.following,
    required this.isOwner, required this.hasSeat, required this.micOn, required this.audioReady,
    required this.english, required this.audioError, required this.onRefresh, required this.onFollow,
    required this.onTakeSeat, required this.onMemberTap, required this.onSendChat,
    required this.onMicToggle, required this.onHoldStart, required this.onHoldEnd,
    required this.onMore, required this.onGift, required this.onSettings, required this.onGames,
    required this.onManageMembers, required this.onLeave, required this.onToggleMicLock, required this.onToggleSeatLock, required this.onShare,
  });
  final Map<String,dynamic> room;
  final List<Map<String,dynamic>> members;
  final String currentUserId;
  final Stream<List<Map<String,dynamic>>> messagesStream;
  final TextEditingController chatController;
  final Set<String> activeSpeakerIds;
  final int followerCount, roomPoints;
  final bool following, isOwner, hasSeat, micOn, audioReady, english;
  final String? audioError;
  final VoidCallback onRefresh, onFollow, onSendChat, onMicToggle, onHoldStart, onHoldEnd;
  final VoidCallback onMore, onGift, onSettings, onGames, onManageMembers, onLeave, onToggleMicLock, onShare;
  final void Function(int,bool) onToggleSeatLock;
  final ValueChanged<int> onTakeSeat;
  final void Function(Map<String,dynamic>,int) onMemberTap;
  @override State<VoiceRoomLayout> createState()=>_VoiceRoomLayoutState();
}

class _VoiceRoomLayoutState extends State<VoiceRoomLayout> with TickerProviderStateMixin {
  final _scroll=ScrollController();
  late final AnimationController _backgroundMotion;
  late final AnimationController _entranceController;
  late final Animation<double> _entranceOpacity;
  late final Animation<Offset> _entranceSlide;
  Set<String> _knownMemberIds=<String>{};
  String? _entranceName;
  bool _auto=true,_newMessages=false,_chatOpen=false,_minimized=false,_all=true;
  int _lastCount=0;
  AppLocalizations get t=>AppLocalizations.of(context)!;

  @override void initState(){
    super.initState();
    _scroll.addListener(_scrollChanged);
    _backgroundMotion=AnimationController(vsync:this,duration:const Duration(seconds:12));
    if((widget.room['background_key']??'').toString().startsWith('room_animated_'))_backgroundMotion.repeat(reverse:true);
    _knownMemberIds=widget.members.map((m)=>m['user_id']?.toString()??'').where((id)=>id.isNotEmpty).toSet();
    _entranceController=AnimationController(vsync:this,duration:const Duration(milliseconds:2600));
    _entranceOpacity=TweenSequence<double>([
      TweenSequenceItem(tween:Tween<double>(begin:0.0,end:1.0).chain(CurveTween(curve:Curves.easeOut)),weight:20),
      TweenSequenceItem(tween:ConstantTween<double>(1.0),weight:60),
      TweenSequenceItem(tween:Tween<double>(begin:1.0,end:0.0).chain(CurveTween(curve:Curves.easeIn)),weight:20),
    ]).animate(_entranceController);
    _entranceSlide=Tween<Offset>(begin:const Offset(0,.22),end:Offset.zero).animate(CurvedAnimation(parent:_entranceController,curve:Curves.easeOutCubic));
  }
  @override void didUpdateWidget(covariant VoiceRoomLayout oldWidget){
    super.didUpdateWidget(oldWidget);
    final isAnimated=(widget.room['background_key']??'').toString().startsWith('room_animated_');
    if(isAnimated&&!_backgroundMotion.isAnimating)_backgroundMotion.repeat(reverse:true);
    if(!isAnimated&&_backgroundMotion.isAnimating){_backgroundMotion.stop();_backgroundMotion.value=0;}
    final next=widget.members.map((m)=>m['user_id']?.toString()??'').where((id)=>id.isNotEmpty).toSet();
    final joined=next.difference(_knownMemberIds);
    _knownMemberIds=next;
    if(joined.isNotEmpty){
      final id=joined.first;
      Map<String,dynamic>? member;
      for(final m in widget.members){if(m['user_id']?.toString()==id){member=m;break;}}
      final profile=member?['profile'] as Map<String,dynamic>?;
      _entranceName=(profile?['display_name']??'').toString();
      if(_entranceName!.isEmpty)_entranceName=widget.english?'A new member':'عضو جديد';
      if((widget.room['entrance_effect']??'none')!='none')_entranceController.forward(from:0);
    }
  }
  @override void dispose(){_scroll.removeListener(_scrollChanged);_scroll.dispose();_backgroundMotion.dispose();_entranceController.dispose();super.dispose();}

  void _scrollChanged(){
    if(!_scroll.hasClients)return;
    final bottom=_scroll.position.maxScrollExtent-_scroll.position.pixels<48;
    if(bottom&&(!_auto||_newMessages)){setState(()=>_auto=true);setState(()=>_newMessages=false);}
    else if(!bottom&&_auto)setState(()=>_auto=false);
  }
  void _messageCount(int n){
    if(n==_lastCount)return;
    final added=n>_lastCount;_lastCount=n;
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted)return;
      if(_auto)_toBottom();else if(added)setState(()=>_newMessages=true);
    });
  }
  void _toBottom(){
    if(!_scroll.hasClients)return;
    _scroll.animateTo(_scroll.position.maxScrollExtent,duration:AlfredoTokens.motionStandard,curve:AlfredoTokens.motionCurve);
    if(_newMessages)setState(()=>_newMessages=false);
  }
  Future<void> _emojiPicker()async{
    if(!_chatOpen)setState(()=>_chatOpen=true);
    const values=['😀','😂','😍','🥰','🔥','❤️','👏','🎉','🎁','🌹','💎','✨','😎','🥳','🤍','💜'];
    final value=await showModalBottomSheet<String>(context:context,backgroundColor:AlfredoTokens.surface,builder:(c)=>SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:Wrap(spacing:14,runSpacing:14,children:values.map((e)=>InkWell(onTap:()=>Navigator.pop(c,e),child:Padding(padding:const EdgeInsets.all(7),child:Text(e,style:const TextStyle(fontSize:27))))).toList()))));
    if(value==null)return;
    final c=widget.chatController;final old=c.value;final a=old.selection.start<0?old.text.length:old.selection.start;final b=old.selection.end<0?old.text.length:old.selection.end;
    final next=old.text.replaceRange(a,b,value);c.value=TextEditingValue(text:next,selection:TextSelection.collapsed(offset:a+value.length));
  }
  void _volumeHint()=>showDialog<void>(context:context,builder:(c)=>AlertDialog(
    backgroundColor:AlfredoTokens.surface,title:Text(t.roomVolume),content:Text(t.roomVolumeHint),
    actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(widget.english?'OK':'حسناً'))],
  ));
  void _utility(String label)=>showModalBottomSheet<void>(context:context,backgroundColor:AlfredoTokens.surface,builder:(c)=>SafeArea(child:Padding(
    padding:const EdgeInsets.all(22),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.auto_awesome_rounded,color:AlfredoTokens.gold,size:32),const SizedBox(height:10),Text(label,style:Theme.of(c).textTheme.titleMedium),
      Text(widget.english?'This tool will be connected in a later update.':'هذه الأداة ستُربط بوظيفتها في تحديث لاحق.',textAlign:TextAlign.center,style:const TextStyle(color:AlfredoTokens.textSecondary)),
    ]),
  )));

  @override Widget build(BuildContext context){
    final room=widget.room;final count=(((room['mic_count'] as num?)?.toInt()??18).clamp(1,30)).toInt();
    final lockedMicSeats=(room['locked_mic_seats'] as List? ?? const []).map((v)=>(v as num).toInt()).toSet();
    final seats=<int,Map<String,dynamic>>{};
    for(final m in widget.members){final n=m['seat_number'];if(n is int)seats[n]=m;}
    final cover=room['cover_url']?.toString();final bg=(cover!=null&&cover.isNotEmpty)?cover:_backgrounds[room['background_key']?.toString()??''];
    final owner=room['owner'] as Map<String,dynamic>?;
    final listeners=widget.members;
    Map<String,dynamic>? currentMember;
    for(final m in widget.members){if(m['user_id']==widget.currentUserId){currentMember=m;break;}}
    final agencyRole=currentMember?['agency_role']?.toString();
    final roomRole=(agencyRole??currentMember?['staff_role']??'member').toString();
    final canManage=widget.isOwner||roomRole=='agent'||roomRole=='assistant'||roomRole=='moderator';
    final canToggleMicLock=widget.isOwner||(agencyRole!=null
      ? roomRole=='agent'||roomRole=='assistant'||roomRole=='moderator'
      : roomRole=='moderator');
    final canManageSettings=widget.isOwner||roomRole=='agent'||roomRole=='assistant';
    final canManageSeatLocks=roomRole=='agent'||roomRole=='assistant'||roomRole=='moderator';
    return Scaffold(
      backgroundColor:AlfredoTokens.background,
      body:Stack(fit:StackFit.expand,children:[
        if(bg!=null&&bg.isNotEmpty)Positioned.fill(child:
          (room['background_key']??'').toString().startsWith('room_animated_')
           ?AnimatedBuilder(animation:_backgroundMotion,builder:(context,child)=>Transform.scale(scale:1+_backgroundMotion.value*.045,child:child),child:Image.network(bg,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const _RoomGradient()))
           :Image.network(bg,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const _RoomGradient())
        ) else const Positioned.fill(child:_RoomGradient()),
        Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
          begin:Alignment.topCenter,end:Alignment.bottomCenter,
          colors:[const Color(0x22090316),const Color(0x992E1065),const Color(0xF0090316)],
          stops:const [0,.42,1],
         )))),
        if(_entranceName!=null&&(room['entrance_effect']??'none')!='none')
          Positioned(top:MediaQuery.of(context).size.height*.30,left:18,right:18,child:IgnorePointer(child:FadeTransition(
            opacity:_entranceOpacity,
            child:SlideTransition(position:_entranceSlide,child:Center(child:Container(
              padding:const EdgeInsets.symmetric(horizontal:22,vertical:15),
              decoration:BoxDecoration(
                gradient:LinearGradient(colors:(room['entrance_effect']=='entrance_celestial'||room['entrance_effect']=='gold')
                  ?const [Color(0xFFFFE7A3),Color(0xFF8A5415),Color(0xFFFFD978)]
                  :(room['entrance_effect']=='entrance_phoenix'||room['entrance_effect']=='purple')
                    ?const [Color(0xFFB78AFF),Color(0xFF54258A),Color(0xFF241047)]
                    :const [Color(0xFF54208B),Color(0xFF210B42)]),
                borderRadius:BorderRadius.circular(22),border:Border.all(color:AlfredoTokens.gold,width:1.3),
                boxShadow:[BoxShadow(color:AlfredoTokens.gold.withOpacity(.25),blurRadius:24,spreadRadius:2)],
              ),
              child:Column(mainAxisSize:MainAxisSize.min,children:[
                Icon(room['entrance_effect']=='entrance_phoenix'?Icons.local_fire_department_rounded:room['entrance_effect']=='entrance_celestial'?Icons.auto_awesome_rounded:Icons.stars_rounded,color:room['entrance_effect']=='entrance_phoenix'||room['entrance_effect']=='entrance_celestial'?const Color(0xFFFFE7A3):Colors.white,size:32),
                const SizedBox(height:5),
                Text(_entranceName!,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:17)),
                Text(widget.english?'has entered the room':'دخل الغرفة',style:const TextStyle(color:Colors.white70,fontSize:11)),
              ]),
             ))),
          ))),
        SafeArea(child:Column(children:[
          RoomHeader(
            room:room,owner:owner,roomId:room['id']?.toString()??'',onlineCount:widget.members.length,
            listeners:listeners,followerCount:widget.followerCount,roomPoints:widget.roomPoints,
            isFollowing:widget.following,canManageMembers:canManage,canToggleMicLock:canToggleMicLock,isOwner:widget.isOwner,
            onMinimize:()=>setState(()=>_minimized=!_minimized),onRefresh:widget.onRefresh,
            onFollow:widget.onFollow,onManageMembers:widget.onManageMembers,onSettings:widget.onSettings,
            onLeave:widget.onLeave,onToggleMicLock:widget.onToggleMicLock,english:widget.english,canManageSettings:canManageSettings,
          ),
          if(widget.audioError!=null)Container(
            margin:const EdgeInsets.fromLTRB(12,4,12,6),padding:const EdgeInsets.all(9),
            decoration:BoxDecoration(color:Theme.of(context).colorScheme.error.withOpacity(.16),borderRadius:BorderRadius.circular(12),border:Border.all(color:Theme.of(context).colorScheme.error.withOpacity(.4))),
            child:Text(widget.audioError!,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:10)),
          ),
          if(!_minimized)...[
            if ((room['description'] ?? '').toString().trim().isNotEmpty ||
                (room['welcome_message'] ?? '').toString().trim().isNotEmpty ||
                (room['announcement'] ?? '').toString().trim().isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 2, 12, 5),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xD9170A2E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x73C084FC), width: 1.2),
                  boxShadow: [BoxShadow(color: AlfredoTokens.primary.withOpacity(.20), blurRadius: 18)],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if ((room['description'] ?? '').toString().trim().isNotEmpty)
                    Text(room['description'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AlfredoTokens.textSecondary, fontSize: 10)),
                  if ((room['welcome_message'] ?? '').toString().trim().isNotEmpty)
                    Text('👋 ' + room['welcome_message'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 10)),
                  if ((room['announcement'] ?? '').toString().trim().isNotEmpty)
                    Text('📌 ' + room['announcement'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AlfredoTokens.gold, fontSize: 10)),
                ]),
              ),
            const SizedBox(height:4),
            Flexible(flex:8,child:GridView.builder(
              padding:const EdgeInsets.fromLTRB(10,4,10,7),itemCount:count,
              gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:6,crossAxisSpacing:3,mainAxisSpacing:4,childAspectRatio:.82),
              itemBuilder:(c,i){
                final n=i+1;final m=seats[n];
                return MicSeat(
                  key:ValueKey('seat-'+n.toString()),
                  seatNumber:n,member:m,isActiveSpeaker:m!=null&&widget.activeSpeakerIds.contains(m['user_id']?.toString()),
                  micFrame:room['mic_frame']?.toString()??'default',
                  locked:lockedMicSeats.contains(n),
                  canManageLock:canManageSeatLocks&&(m==null||lockedMicSeats.contains(n)),
                  onToggleLock:()=>widget.onToggleSeatLock(n,lockedMicSeats.contains(n)),
                  onTap:()=>m==null?widget.onTakeSeat(n):widget.onMemberTap(m,n),english:widget.english,
                );
              },
            )),
            const SizedBox(height:2),
            Expanded(flex:2,child:_chatPanel()),
          ]else Expanded(child:Center(child:FilledButton.icon(
            onPressed:()=>setState(()=>_minimized=false),icon:const Icon(Icons.keyboard_arrow_down_rounded),
            label:Text(widget.english?'Return to room':'العودة إلى الغرفة'),
          ))),
          RoomBottomBar(
            controller:widget.chatController,chatExpanded:_chatOpen,chatEnabled:widget.following||widget.isOwner,
            micOn:widget.micOn,hasSeat:widget.hasSeat,audioReady:widget.audioReady,
            onToggleChat:()=>setState(()=>_chatOpen=!_chatOpen),onEmoji:_emojiPicker,onVolume:_volumeHint,
            onMicToggle:widget.onMicToggle,onHoldStart:widget.onHoldStart,onHoldEnd:widget.onHoldEnd,
            onMore:widget.onMore,onGift:widget.onGift,onSend:widget.onSendChat,onLeave:widget.onLeave,
            onMusic:()=>_utility(t.roomMusic),onGames:widget.onGames,
            onDailyMission:()=>_utility(t.roomDailyMission),onShare:widget.onShare,english:widget.english,
          ),
        ])),
      ]),
    );
  }

  Widget _chatPanel(){
    return Padding(
      padding:const EdgeInsets.fromLTRB(12,0,12,2),
      child:Container(
        decoration:BoxDecoration(
          color:const Color(0xD9170A2E),
          borderRadius:BorderRadius.circular(18),
          border:Border.all(color:const Color(0x66C084FC),width:1.1),
          boxShadow:[BoxShadow(color:AlfredoTokens.primary.withOpacity(.16),blurRadius:16)],
        ),
        child:StreamBuilder<List<Map<String,dynamic>>>(
        stream:widget.messagesStream,
        builder:(c,s){
          if(s.hasError)return Align(alignment:Alignment.bottomCenter,child:Text(s.error.toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:9,color:Colors.white70)));
          if(!s.hasData)return const SizedBox.shrink();
          final all=s.data!;_messageCount(all.length);
          final visible=all.where((m){final id=m['sender_id']?.toString()??'';final system=id.isEmpty||id=='system';return _all||!system;}).toList();
          if(visible.isEmpty)return const SizedBox.shrink();
          return Stack(children:[
            ListView.builder(
              controller:_scroll,
              padding:const EdgeInsets.only(bottom:18,top:2),
              itemCount:visible.length,
              itemBuilder:(c,i){
                final m=visible[i];final id=m['sender_id']?.toString()??'';final system=id.isEmpty||id=='system';
                Map<String,dynamic>? profile;
                for(final member in widget.members){if(member['user_id']?.toString()==id){profile=member['profile'] as Map<String,dynamic>?;break;}}
                return ChatBubble(message:m,profile:profile,isMine:id==widget.currentUserId,isSystem:system,english:widget.english);
              },
            ),
            if(_newMessages)Positioned(bottom:0,left:0,right:0,child:Center(child:TextButton.icon(
              onPressed:(){setState(()=>_auto=true);_toBottom();},
              icon:const Icon(Icons.south_rounded,size:14),
              label:Text(t.roomNewMessages),
              style:TextButton.styleFrom(backgroundColor:AlfredoTokens.primary,foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:12,vertical:3),minimumSize:const Size(0,28)),
            ))),
          ]);
        },
      ),
      ),
    );
  }
}

class _RoomGradient extends StatelessWidget{
  const _RoomGradient();
  @override Widget build(BuildContext context)=>const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
    begin:Alignment.topRight,end:Alignment.bottomLeft,
    colors:[Color(0xFF2E1065),Color(0xFF130629),Color(0xFF090316),Color(0xFF04010A)],
    stops:[0,.34,.72,1],
  )));
}

class RoomHeader extends StatelessWidget{
  const RoomHeader({
    super.key,required this.room,required this.owner,required this.roomId,required this.onlineCount,
    required this.listeners,required this.followerCount,required this.roomPoints,required this.isFollowing,
    required this.canManageMembers,required this.canToggleMicLock,required this.isOwner,required this.onMinimize,required this.onRefresh,
    required this.onFollow,required this.onManageMembers,required this.onSettings,required this.onLeave,required this.onToggleMicLock,required this.english,required this.canManageSettings,
  });
  final Map<String,dynamic> room;
  final Map<String,dynamic>? owner;
  final String roomId;
  final int onlineCount,followerCount,roomPoints;
  final List<Map<String,dynamic>> listeners;
  final bool isFollowing,canManageMembers,canToggleMicLock,isOwner,english,canManageSettings;
  final VoidCallback onMinimize,onRefresh,onFollow,onManageMembers,onSettings,onLeave,onToggleMicLock;

  @override Widget build(BuildContext context){
    final t=AppLocalizations.of(context)!;
    final cover=room['cover_url']?.toString();
    final ownerAvatar=owner?['avatar_url']?.toString();
    final avatar=cover!=null&&cover.isNotEmpty?cover:ownerAvatar;
    final name=room['name']?.toString()??'Alfredo';
    final micLocked=room['mic_locked']==true;
    return Padding(
      padding:const EdgeInsets.fromLTRB(10,6,10,3),
      child:Column(children:[
        Directionality(textDirection:TextDirection.ltr,child:Row(children:[
          RoyalAvatarFrame(
            size:38,showCrown:false,accent:AlfredoTokens.gold,
            child:avatar!=null&&avatar.isNotEmpty
              ?Image.network(avatar,fit:BoxFit.cover,errorBuilder:(_,__,___)=>_fallback())
              :_fallback(),
          ),
          const SizedBox(width:8),
          Expanded(child:Directionality(textDirection:Directionality.of(context),child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:14,fontWeight:FontWeight.w800)),
              Text('ID: $roomId',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Colors.white.withOpacity(.68),fontSize:8)),
            ],
          ))),
          const SizedBox(width:6),
          InkWell(onTap:onFollow,borderRadius:BorderRadius.circular(18),child:Container(
            padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),
            decoration:BoxDecoration(color:AlfredoTokens.gold.withOpacity(.12),borderRadius:BorderRadius.circular(18),border:Border.all(color:AlfredoTokens.gold.withOpacity(.38))),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              Icon(isFollowing?Icons.favorite_rounded:Icons.person_add_alt_1_rounded,color:AlfredoTokens.gold,size:13),
              const SizedBox(width:4),
              Text(followerCount.toString(),style:const TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w800)),
            ]),
          )),
          IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:34,height:36),
            tooltip:t.roomLeave,onPressed:onLeave,icon:const Icon(Icons.close_rounded,color:Colors.white,size:21)),
        ])),
        const SizedBox(height:5),
        Row(children:[
          Text(onlineCount.toString()+' '+t.roomMembers,style:const TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w700)),
          const SizedBox(width:7),
          Expanded(child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
            ...listeners.map((m){
              final p=m['profile'] as Map<String,dynamic>?;final url=p?['avatar_url']?.toString();
              final n=p?['display_name']?.toString()??'Member';
              final vip=(p?['vip_level'] as num?)?.toInt()??1;
              return Padding(padding:const EdgeInsetsDirectional.only(end:4),child:Tooltip(message:n,child:Container(
                padding:const EdgeInsets.all(1.3),
                decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:vip>1?AlfredoTokens.gold:Colors.white.withOpacity(.35),width:1)),
                child:CircleAvatar(radius:10,backgroundColor:AlfredoTokens.surfaceElevated,
                  backgroundImage:url!=null&&url.isNotEmpty?NetworkImage(url):null,
                  child:url==null||url.isEmpty?const Icon(Icons.person,size:10,color:Colors.white):null),
              )));
            }),
          ]))),
          if(micLocked)_HeaderBadge(icon:Icons.lock_rounded,label:english?'Mics locked':'المايكات مقفلة',color:AlfredoTokens.gold),
          if(canToggleMicLock)IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:30,height:30),
            tooltip:micLocked?(english?'Unlock mics':'فتح المايكات'):(english?'Lock mics':'قفل المايكات'),
            onPressed:onToggleMicLock,icon:Icon(micLocked?Icons.lock_open_rounded:Icons.lock_rounded,color:AlfredoTokens.gold,size:16)),
          if(canManageMembers)IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:30,height:30),
            tooltip:'Members',onPressed:onManageMembers,icon:const Icon(Icons.people_alt_rounded,color:Colors.white,size:16)),
          if(canManageSettings)IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:30,height:30),
            tooltip:'Settings',onPressed:onSettings,icon:const Icon(Icons.tune_rounded,color:Colors.white,size:16)),
          IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:30,height:30),
            tooltip:t.roomRefresh,onPressed:onRefresh,icon:const Icon(Icons.refresh_rounded,color:Colors.white,size:16)),
          IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:30,height:30),
            tooltip:t.roomMinimize,onPressed:onMinimize,icon:const Icon(Icons.keyboard_arrow_up_rounded,color:Colors.white,size:18)),
        ]),
      ]),
    );
  }
  Widget _fallback()=>Container(color:AlfredoTokens.surfaceElevated,alignment:Alignment.center,child:const Icon(Icons.graphic_eq_rounded,color:AlfredoTokens.primary,size:27));
}

class _HeaderBadge extends StatelessWidget{
  const _HeaderBadge({required this.icon,required this.label,required this.color});
  final IconData icon;final String label;final Color color;
  @override Widget build(BuildContext context)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:6,vertical:3),
    decoration:BoxDecoration(color:color.withOpacity(.13),borderRadius:BorderRadius.circular(20),border:Border.all(color:color.withOpacity(.35))),
    child:Row(mainAxisSize:MainAxisSize.min,children:[Icon(icon,color:color,size:8),const SizedBox(width:3),Text(label,style:TextStyle(color:color,fontSize:8,fontWeight:FontWeight.w700))]),
  );
}

class MicSeat extends StatefulWidget{
  const MicSeat({super.key,required this.seatNumber,required this.member,required this.isActiveSpeaker,required this.micFrame,required this.onTap,required this.english,this.locked=false,this.canManageLock=false,this.onToggleLock});
  final int seatNumber;final Map<String,dynamic>? member;final bool isActiveSpeaker,english,locked,canManageLock;final String micFrame;final VoidCallback onTap;final VoidCallback? onToggleLock;
  @override State<MicSeat> createState()=>_MicSeatState();
}
class _MicSeatState extends State<MicSeat> with SingleTickerProviderStateMixin{
  late final AnimationController _pulse=AnimationController(vsync:this,duration:const Duration(milliseconds:900));
  @override void didChangeDependencies(){super.didChangeDependencies();_sync();}
  @override void didUpdateWidget(covariant MicSeat old){super.didUpdateWidget(old);if(old.isActiveSpeaker!=widget.isActiveSpeaker||old.member!=widget.member)_sync();}
  bool get _hasAnimatedName{
    final profile=widget.member?['profile'] as Map?;
    final cosmetics=profile?['cosmetics'] as Map?;
    return cosmetics?['animated_name'] is Map;
  }
  void _sync(){
    if((widget.isActiveSpeaker||_hasAnimatedName)&&!MediaQuery.of(context).disableAnimations){
      if(!_pulse.isAnimating)_pulse.repeat(reverse:true);
    }else{_pulse.stop();_pulse.value=0;}
  }
  @override void dispose(){_pulse.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final m=widget.member;final p=m?['profile'] as Map<String,dynamic>?;final avatar=p?['avatar_url']?.toString();
    final name=p?['display_name']?.toString()??(widget.english?'Empty':'فارغ');final level=p?['support_level']??1;final vip=(p?['vip_level'] as num?)?.toInt()??1;final muted=m?['is_muted']==true||m?['admin_muted']==true;final agencyRole=m?['agency_role']?.toString();
    final cosmetics=p?['cosmetics'] as Map? ?? const {};
    final nameCosmetic=cosmetics['animated_name'] as Map?;
    final nameKey=nameCosmetic?['asset_key']?.toString()??'';
    final badgeCosmetic=cosmetics['achievement_badge'] as Map?;
    final roomFrame=switch(widget.micFrame){
      'gold'||'mic_flame'=>AlfredoTokens.gold,
      'purple'||'mic_stardust'=>const Color(0xFFB58CFF),
      'diamond'=>const Color(0xFF7BD9FF),
      _=>AlfredoTokens.primary,
    };
    final personalFrame=p?['profile_frame']?.toString()??'default';
    final frame=personalFrame=='default'?roomFrame:switch(personalFrame){
      'gold'||'frame_solar_flare'=>AlfredoTokens.gold,
      'purple'||'frame_void_crown'=>const Color(0xFFB58CFF),
      'diamond'=>const Color(0xFF7BD9FF),
      _=>roomFrame,
    };
    return InkWell(onTap:widget.locked?null:widget.onTap,borderRadius:BorderRadius.circular(15),child:Column(children:[
      const SizedBox(height:2),
      AnimatedScale(
        scale:m!=null?1:.92,
        duration:MediaQuery.of(context).disableAnimations?Duration.zero:AlfredoTokens.motionStandard,
        curve:AlfredoTokens.motionCurve,
        child:AnimatedBuilder(animation:_pulse,builder:(c,child)=>Transform.scale(
          scale:widget.isActiveSpeaker&&!MediaQuery.of(context).disableAnimations?1+_pulse.value*.045:1,
          child:RoyalAvatarFrame(
            size:43,
            accent:widget.isActiveSpeaker?AlfredoTokens.gold:(m!=null?frame:Colors.white38),
            active:widget.isActiveSpeaker||personalFrame!='default'||widget.micFrame!='default',
            animated:personalFrame.startsWith('frame_')||widget.micFrame.startsWith('mic_'),
            child:Stack(fit:StackFit.expand,children:[
              if(widget.locked)Container(color:AlfredoTokens.surfaceElevated,child:const Icon(Icons.lock_rounded,color:AlfredoTokens.gold,size:20))
              else if(avatar!=null&&avatar.isNotEmpty)Image.network(avatar,fit:BoxFit.cover,errorBuilder:(_,__,___)=>_fallback())
              else _fallback(),
              if(widget.canManageLock)Positioned(top:0,right:0,child:GestureDetector(
                onTap:widget.onToggleLock,
                child:Container(width:16,height:16,decoration:BoxDecoration(color:AlfredoTokens.surface,shape:BoxShape.circle,border:Border.all(color:AlfredoTokens.gold,width:.8)),
                  child:Icon(widget.locked?Icons.lock_open_rounded:Icons.lock_outline_rounded,color:AlfredoTokens.gold,size:10)),
              )),
              if(muted)Positioned(bottom:1,right:1,child:Container(
                width:17,height:17,decoration:BoxDecoration(color:AlfredoTokens.coral,shape:BoxShape.circle,border:Border.all(color:AlfredoTokens.background,width:1.5)),
                child:const Icon(Icons.mic_off_rounded,color:Colors.white,size:10),
              )),
            ]),
          ),
        )),
      ),
      const SizedBox(height:3),
      if(m!=null)Row(mainAxisSize:MainAxisSize.min,children:[
        if(agencyRole!=null&&agencyRole!='member')Padding(padding:const EdgeInsetsDirectional.only(end:2),child:Icon(
          Icons.verified_rounded,size:10,
          color:agencyRole=='assistant'?Colors.redAccent:agencyRole=='moderator'?Colors.lightBlueAccent:AlfredoTokens.gold,
        )),
        if(badgeCosmetic!=null)Padding(padding:const EdgeInsetsDirectional.only(end:2),child:Icon(
          badgeCosmetic['asset_key']=='badge_legend'?Icons.workspace_premium_rounded:Icons.military_tech_rounded,
          size:10,color:badgeCosmetic['asset_key']=='badge_legend'?AlfredoTokens.gold:const Color(0xFFB78AFF),
        )),
        AnimatedBuilder(animation:_pulse,builder:(context,child)=>Transform.scale(
          scale:nameCosmetic!=null&&!MediaQuery.of(context).disableAnimations?1+_pulse.value*.035:1,
          child:Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(
            color:nameKey=='name_royal_gold'?AlfredoTokens.gold:nameKey=='name_nebula'?const Color(0xFFD8B8FF):Colors.white,
            fontSize:9,fontWeight:FontWeight.w700,
            shadows:nameCosmetic==null?null:[Shadow(color:nameKey=='name_royal_gold'?AlfredoTokens.gold:const Color(0xFFB78AFF),blurRadius:5)],
          )),
        )),
      ]) else Text(widget.locked?'🔒':widget.seatNumber.toString(),maxLines:1,overflow:TextOverflow.ellipsis,
        style:const TextStyle(color:AlfredoTokens.textSecondary,fontSize:9,fontWeight:FontWeight.w600)),
      if(m!=null)Row(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.diamond_rounded,color:AlfredoTokens.gold,size:9),const SizedBox(width:2),
        Text(level.toString(),style:const TextStyle(color:AlfredoTokens.gold,fontSize:8)),
        if(vip>1)...[const SizedBox(width:3),const Icon(Icons.workspace_premium_rounded,color:AlfredoTokens.gold,size:9),Text('V$vip',style:const TextStyle(color:AlfredoTokens.gold,fontSize:7,fontWeight:FontWeight.w800))],
        if(muted)...[const SizedBox(width:3),const Icon(Icons.mic_off_rounded,color:AlfredoTokens.coral,size:10)],
      ])else Icon(widget.locked?Icons.lock_rounded:Icons.mic_none_rounded,size:10,color:widget.locked?AlfredoTokens.gold:Colors.white54),
    ]));
  }
  Widget _fallback()=>Container(color:Colors.white.withOpacity(.07),alignment:Alignment.center,child:Icon(widget.member==null?Icons.mic_none_rounded:Icons.person_rounded,color:widget.member==null?Colors.white70:AlfredoTokens.textPrimary,size:19));
}

class ChatBubble extends StatelessWidget{
  const ChatBubble({super.key,required this.message,required this.profile,required this.isMine,required this.isSystem,required this.english});
  final Map<String,dynamic> message;final Map<String,dynamic>? profile;final bool isMine,isSystem,english;
  @override Widget build(BuildContext context){
    final text=message['body']?.toString()??'';
    if(isSystem)return Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Center(child:Container(
      padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),decoration:BoxDecoration(color:AlfredoTokens.gold.withOpacity(.10),borderRadius:BorderRadius.circular(20)),
      child:Text(text,style:const TextStyle(color:AlfredoTokens.gold,fontSize:9)),
    )));
    final avatar=profile?['avatar_url']?.toString();final name=profile?['display_name']?.toString()??(english?'Member':'عضو');final level=profile?['support_level']??1;final vip=(profile?['vip_level'] as num?)?.toInt()??1;
    final cosmetics=profile?['cosmetics'] as Map? ?? const {};
    final nameCosmetic=cosmetics['animated_name'] as Map?;
    final nameKey=nameCosmetic?['asset_key']?.toString()??'';
    final badgeCosmetic=cosmetics['achievement_badge'] as Map?;
    const colors=[AlfredoTokens.gold,Color(0xFFC59BFF),Color(0xFFE8C78A),Color(0xFFB987E8),Color(0xFFF2D9A2)];
    final index=(profile?['user_code']?.toString().hashCode??name.hashCode).abs()%colors.length;
    return Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(
      crossAxisAlignment:CrossAxisAlignment.end,mainAxisAlignment:isMine?MainAxisAlignment.end:MainAxisAlignment.start,
      children:[
        if(!isMine)Padding(padding:const EdgeInsetsDirectional.only(end:6),child:Container(
          padding:const EdgeInsets.all(1.2),
          decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(
            color:switch(profile?['profile_frame']?.toString()??'default'){
              'gold'=>AlfredoTokens.gold,'purple'=>const Color(0xFFB58CFF),'diamond'=>AlfredoTokens.gold,_=>vip>1?AlfredoTokens.gold:Colors.white38,
            },width:1.2)),
          child:CircleAvatar(
            radius:12,backgroundColor:AlfredoTokens.surfaceElevated,backgroundImage:avatar!=null&&avatar.isNotEmpty?NetworkImage(avatar):null,
            child:avatar==null||avatar.isEmpty?const Icon(Icons.person,size:13,color:Colors.white):null,
          ),
        )),
        Flexible(child:ClipRRect(borderRadius:BorderRadius.only(topLeft:const Radius.circular(15),topRight:const Radius.circular(15),bottomLeft:Radius.circular(isMine?15:4),bottomRight:Radius.circular(isMine?4:15)),child:BackdropFilter(
          filter:ui.ImageFilter.blur(sigmaX:12,sigmaY:12),
          child:Container(constraints:const BoxConstraints(maxWidth:280),padding:const EdgeInsets.symmetric(horizontal:11,vertical:7),
            decoration:BoxDecoration(color:isMine?AlfredoTokens.primary.withOpacity(.18):Colors.white.withOpacity(.10),
              borderRadius:BorderRadius.only(topLeft:const Radius.circular(15),topRight:const Radius.circular(15),bottomLeft:Radius.circular(isMine?15:4),bottomRight:Radius.circular(isMine?4:15)),
              border:Border.all(color:isMine?AlfredoTokens.primary.withOpacity(.40):Colors.white.withOpacity(.18))),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(mainAxisSize:MainAxisSize.min,children:[
                if(badgeCosmetic!=null)Padding(padding:const EdgeInsetsDirectional.only(end:3),child:Icon(
                  badgeCosmetic['asset_key']=='badge_legend'?Icons.workspace_premium_rounded:Icons.military_tech_rounded,
                  color:badgeCosmetic['asset_key']=='badge_legend'?AlfredoTokens.gold:const Color(0xFFB78AFF),size:10,
                )),
                Flexible(child:Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(
                  color:nameKey=='name_royal_gold'?AlfredoTokens.gold:nameKey=='name_nebula'?const Color(0xFFD8B8FF):colors[index],
                  fontSize:9,fontWeight:FontWeight.w800,
                  shadows:nameCosmetic==null?null:[Shadow(color:nameKey=='name_royal_gold'?AlfredoTokens.gold:const Color(0xFFB78AFF),blurRadius:5)],
                ))),
                if(vip>1)...[const SizedBox(width:4),const Icon(Icons.workspace_premium_rounded,color:AlfredoTokens.gold,size:10),Text('VIP $vip',style:const TextStyle(color:AlfredoTokens.gold,fontSize:8,fontWeight:FontWeight.w800))],
                const SizedBox(width:5),const Icon(Icons.diamond_rounded,color:AlfredoTokens.primary,size:10),
                Text(level.toString(),style:const TextStyle(color:AlfredoTokens.gold,fontSize:8)),
              ]),
              Text(text,style:const TextStyle(color:Colors.white,fontSize:12,height:1.3)),
            ]),
          ),
        ))),
        if(isMine)const SizedBox(width:6),
      ],
    ));
  }
}

class RoomBottomBar extends StatelessWidget{
  const RoomBottomBar({
    super.key,required this.controller,required this.chatExpanded,required this.chatEnabled,required this.micOn,required this.hasSeat,required this.audioReady,
    required this.onToggleChat,required this.onEmoji,required this.onVolume,required this.onMicToggle,required this.onHoldStart,required this.onHoldEnd,
    required this.onMore,required this.onGift,required this.onSend,required this.onLeave,required this.onMusic,required this.onGames,required this.onDailyMission,required this.onShare,required this.english,
  });
  final TextEditingController controller;
  final bool chatExpanded,chatEnabled,micOn,hasSeat,audioReady,english;
  final VoidCallback onToggleChat,onEmoji,onVolume,onMicToggle,onHoldStart,onHoldEnd,onMore,onGift,onSend,onLeave,onMusic,onGames,onDailyMission,onShare;

  @override Widget build(BuildContext context){
    final t=AppLocalizations.of(context)!;
    return Container(
      padding:const EdgeInsets.fromLTRB(9,5,9,7),
      decoration:BoxDecoration(
        gradient:const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xAA090414),Color(0xF5080411)]),
        border:Border(top:BorderSide(color:AlfredoTokens.primary.withOpacity(.65),width:1)),
        boxShadow:[BoxShadow(color:AlfredoTokens.primary.withOpacity(.20),blurRadius:18)],
      ),
      child:SafeArea(top:false,child:Column(mainAxisSize:MainAxisSize.min,children:[
        if(hasSeat&&!micOn)Padding(
          padding:const EdgeInsets.only(bottom:5),
          child:Listener(
            behavior:HitTestBehavior.opaque,
            onPointerDown:(_)=>onHoldStart(),onPointerUp:(_)=>onHoldEnd(),onPointerCancel:(_)=>onHoldEnd(),
            child:Container(
              padding:const EdgeInsets.symmetric(horizontal:15,vertical:5),
              decoration:BoxDecoration(color:AlfredoTokens.primary.withOpacity(.22),borderRadius:BorderRadius.circular(22),border:Border.all(color:AlfredoTokens.gold.withOpacity(.65))),
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                const Icon(Icons.mic_rounded,color:AlfredoTokens.gold,size:17),const SizedBox(width:6),
                Text(english?'Hold to talk':'اضغط باستمرار للتحدث',style:const TextStyle(color:Colors.white,fontSize:10,fontWeight:FontWeight.w700)),
              ]),
            ),
          ),
        ),
        Row(children:[
          InkWell(onTap:onEmoji,borderRadius:BorderRadius.circular(24),child:Container(
            width:38,height:38,decoration:BoxDecoration(shape:BoxShape.circle,color:AlfredoTokens.surfaceElevated.withOpacity(.8),border:Border.all(color:AlfredoTokens.gold.withOpacity(.75))),
            child:const Icon(Icons.emoji_emotions_outlined,color:Colors.white,size:21),
          )),
          const SizedBox(width:7),
          Expanded(child:TextField(
            controller:controller,enabled:chatEnabled,minLines:1,maxLines:2,textInputAction:TextInputAction.send,onSubmitted:(_)=>onSend(),
            style:const TextStyle(color:Colors.white,fontSize:13),
            decoration:InputDecoration(
              hintText:chatEnabled?t.roomMessageHint:t.roomFollowToChat,isDense:true,filled:true,
              fillColor:const Color(0xCC090511),contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:10),
              border:OutlineInputBorder(borderRadius:BorderRadius.circular(24),borderSide:BorderSide(color:AlfredoTokens.primary.withOpacity(.65))),
              enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(24),borderSide:BorderSide(color:AlfredoTokens.primary.withOpacity(.65))),
              focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(24),borderSide:const BorderSide(color:AlfredoTokens.gold,width:1.4)),
            ),
          )),
          const SizedBox(width:6),
          IconButton.filled(onPressed:chatEnabled?onSend:null,icon:const Icon(Icons.send_rounded,size:18),
            style:IconButton.styleFrom(backgroundColor:AlfredoTokens.primary,foregroundColor:Colors.white,minimumSize:const Size(40,40))),
        ]),
        const SizedBox(height:6),
        Row(children:[
          Expanded(child:_RoomAction(icon:Icons.card_giftcard_rounded,label:t.roomGifts,onTap:onGift,accent:AlfredoTokens.gold)),
          Expanded(child:_RoomAction(icon:Icons.sports_esports_rounded,label:english?'Games':'الألعاب',onTap:onGames,accent:const Color(0xFFC7A4FF))),
          Expanded(child:_RoomAction(icon:Icons.share_rounded,label:english?'Share':'مشاركة',onTap:onShare,accent:const Color(0xFFC7A4FF))),
          Expanded(child:_RoomAction(icon:Icons.volume_up_rounded,label:t.roomVolume,onTap:onVolume,accent:AlfredoTokens.gold)),
          Expanded(child:_RoomAction(icon:Icons.call_end_rounded,label:t.roomLeave,onTap:onLeave,accent:AlfredoTokens.coral)),
        ]),
      ])),
    );
  }
}

class _RoomAction extends StatelessWidget{
  const _RoomAction({required this.icon,required this.label,required this.onTap,required this.accent});
  final IconData icon;final String label;final VoidCallback onTap;final Color accent;
  @override Widget build(BuildContext context)=>Padding(
    padding:const EdgeInsets.symmetric(horizontal:3),
    child:InkWell(onTap:onTap,borderRadius:BorderRadius.circular(16),child:Container(
      constraints:const BoxConstraints(minHeight:58),
      padding:const EdgeInsets.symmetric(vertical:6,horizontal:2),
      decoration:BoxDecoration(
        color:const Color(0xE6170A2E),
        borderRadius:BorderRadius.circular(16),
        border:Border.all(color:accent==AlfredoTokens.coral?accent.withOpacity(.65):const Color(0x99C084FC),width:1.1),
        boxShadow:[BoxShadow(color:(accent==AlfredoTokens.coral?accent:AlfredoTokens.primary).withOpacity(.22),blurRadius:13),BoxShadow(color:Colors.black.withOpacity(.22),blurRadius:8,offset:const Offset(0,4))],
      ),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Icon(icon,color:accent,size:23),
        const SizedBox(height:3),
        Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w700)),
      ]),
    )),
  );
}

class _GiftButton extends StatefulWidget{
  const _GiftButton({required this.label,required this.onTap});final String label;final VoidCallback onTap;
  @override State<_GiftButton> createState()=>_GiftButtonState();
}
class _GiftButtonState extends State<_GiftButton> with SingleTickerProviderStateMixin{
  late final AnimationController _rotation=AnimationController(vsync:this,duration:const Duration(seconds:12));
  @override void didChangeDependencies(){super.didChangeDependencies();if(MediaQuery.of(context).disableAnimations){_rotation.stop();_rotation.value=0;}else if(!_rotation.isAnimating)_rotation.repeat();}
  @override void dispose(){_rotation.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>SizedBox(width:54,child:InkWell(onTap:widget.onTap,borderRadius:BorderRadius.circular(18),child:Column(mainAxisSize:MainAxisSize.min,children:[
    AnimatedBuilder(animation:_rotation,builder:(c,child)=>Transform.rotate(angle:MediaQuery.of(c).disableAnimations?0:_rotation.value*6.28318,child:child),
      child:Container(width:42,height:42,decoration:BoxDecoration(shape:BoxShape.circle,
        gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFFFEF08A),Color(0xFFF59E0B),Color(0xFFD97706)]),
        boxShadow:[BoxShadow(color:AlfredoTokens.gold.withOpacity(.22),blurRadius:12,spreadRadius:1)]),
        child:const Icon(Icons.card_giftcard_rounded,color:Color(0xFF24160A),size:22))),
    const SizedBox(height:2),Text(widget.label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:AlfredoTokens.gold,fontSize:7,fontWeight:FontWeight.w700)),
  ])));
}


