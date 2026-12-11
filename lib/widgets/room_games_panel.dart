import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/app_theme.dart';

const _gold = AlfredoTokens.gold;
const _purple = AlfredoTokens.primary;
const _surface = AlfredoTokens.surfaceElevated;

Future<void> showRoomGamesPanel({required BuildContext context, required String roomId, required String userId, required bool english}) async {
  await showModalBottomSheet<void>(
    context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
    builder: (_) => _RoomGamesHub(roomId: roomId, userId: userId, english: english),
  );
}

class _RoomGamesHub extends StatefulWidget {
  const _RoomGamesHub({required this.roomId, required this.userId, required this.english});
  final String roomId, userId;
  final bool english;
  @override State<_RoomGamesHub> createState() => _RoomGamesHubState();
}

class _RoomGamesHubState extends State<_RoomGamesHub> {
  final db = Supabase.instance.client;
  bool busy = false;
  String tr(String a, String b) => widget.english ? b : a;

  Future<void> create(String type) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final id = await db.rpc('create_room_game', params: {'p_room_id': widget.roomId, 'p_game_type': type, 'p_max_players': 4});
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => _RoomGameScreen(gameId: id.toString(), userId: widget.userId, english: widget.english)));
    } catch (e) { toast(friendly(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> open(Map<String,dynamic> game, bool joined, bool canJoin) async {
    try {
      if (!joined && canJoin) await db.rpc('join_room_game', params: {'p_game_id': game['id']});
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => _RoomGameScreen(gameId: game['id'].toString(), userId: widget.userId, english: widget.english)));
    } catch (e) { toast(friendly(e)); }
  }

  String friendly(Object e) {
    final s=e.toString();
    if(s.contains('GAME_FULL')) return tr('الطاولة مكتملة.','This table is full.');
    if(s.contains('GAME_ALREADY_STARTED')) return tr('بدأت المباراة بالفعل.','The match has already started.');
    return tr('تعذر تنفيذ العملية. حاول مرة ثانية.','Could not complete the action. Try again.');
  }
  void toast(String s) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s))); }

  @override Widget build(BuildContext context) {
    final stream=db.from('room_games').stream(primaryKey:['id']).eq('room_id',widget.roomId).order('created_at');
    return Directionality(
      textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,
      child:Container(
        height:MediaQuery.of(context).size.height*.78,
        decoration:const BoxDecoration(color:Color(0xFF10071F),borderRadius:BorderRadius.vertical(top:Radius.circular(26)),border:Border(top:BorderSide(color:_gold))),
        child:SafeArea(top:false,child:Column(children:[
          const SizedBox(height:10),Container(width:42,height:4,decoration:BoxDecoration(color:Colors.white24,borderRadius:BorderRadius.circular(8))),
          Padding(padding:const EdgeInsets.fromLTRB(18,15,18,12),child:Row(children:[
            const Icon(Icons.sports_esports_rounded,color:_gold,size:27),const SizedBox(width:10),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(tr('ألعاب الغرفة','Room games'),style:const TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.w900)),
              Text(tr('العبوا سوا وأنتم داخل الروم الصوتي','Play together without leaving the voice room'),style:const TextStyle(color:Colors.white60,fontSize:10)),
            ])),
            IconButton(onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close_rounded,color:Colors.white70)),
          ])),
          Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Row(children:[
            _choice(Icons.casino_rounded,'LUDO',tr('لودو','Ludo'),busy?null:()=>create('ludo')),
            const SizedBox(width:8),_choice(Icons.style_rounded,'JACKAROO',tr('جاكارو','Jackaroo'),busy?null:()=>create('jackaroo')),
            const SizedBox(width:8),_choice(Icons.layers_rounded,'UNO',tr('أونو','UNO'),busy?null:()=>create('uno')),
          ])),
          if(busy)const Padding(padding:EdgeInsets.all(10),child:LinearProgressIndicator(color:_gold)),
          Padding(padding:const EdgeInsets.fromLTRB(18,18,18,8),child:Align(alignment:AlignmentDirectional.centerStart,child:Text(tr('طاولات الروم','Room tables'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)))),
          Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(
            stream:stream,
            builder:(context,snap){
              if(snap.hasError)return Center(child:Text(tr('تعذر تحميل الطاولات','Could not load tables'),style:const TextStyle(color:Colors.white70)));
              if(!snap.hasData)return const Center(child:CircularProgressIndicator(color:_gold));
              final games=snap.data!.where((g)=>g['status']!='finished').toList().reversed.toList();
              if(games.isEmpty)return Center(child:Text(tr('ماكو طاولات حالياً. أنشئ أول لعبة!','No active tables yet. Create the first game!'),style:const TextStyle(color:Colors.white60)));
              return ListView.separated(
                padding:const EdgeInsets.fromLTRB(14,0,14,18),itemCount:games.length,separatorBuilder:(_,__)=>const SizedBox(height:8),
                itemBuilder:(context,i){
                  final g=games[i];final id=g['id'].toString();final status=g['status'].toString();
                  return StreamBuilder<List<Map<String,dynamic>>>(
                    stream:db.from('room_game_players').stream(primaryKey:['id']).eq('game_id',id).order('seat_no'),
                    builder:(context,ps){
                      final players=ps.data??const <Map<String,dynamic>>[];
                      final joined=players.any((p)=>p['user_id']==widget.userId);
                      final canJoin=status=='waiting'&&players.length<((g['max_players'] as num?)?.toInt()??4);
                      final type=g['game_type'].toString();
                      return Container(
                        padding:const EdgeInsets.all(12),
                        decoration:BoxDecoration(color:_surface,borderRadius:BorderRadius.circular(17),border:Border.all(color:const Color(0x775E35A5))),
                        child:Row(children:[
                          Container(width:43,height:43,decoration:BoxDecoration(color:_purple.withOpacity(.22),borderRadius:BorderRadius.circular(13)),child:Icon(_icon(type),color:_gold)),
                          const SizedBox(width:10),
                          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                            Text(_title(type),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                            Text(players.length.toString()+'/'+(g['max_players']??4).toString()+' • '+(status=='playing'?tr('مباراة جارية','In progress'):tr('بانتظار اللاعبين','Waiting')),style:const TextStyle(color:Colors.white60,fontSize:10)),
                          ])),
                          FilledButton(
                            onPressed:(joined||canJoin)?()=>open(g,joined,canJoin):null,
                            style:FilledButton.styleFrom(backgroundColor:_gold,foregroundColor:const Color(0xFF28133D),disabledBackgroundColor:Colors.white12),
                            child:Text(joined?tr('فتح','Open'):canJoin?tr('انضمام','Join'):tr('مكتملة','Full'),style:const TextStyle(fontSize:11,fontWeight:FontWeight.w900)),
                          ),
                        ]),
                      );
                    },
                  );
                },
              );
            },
          )),
        ])),
      ),
    );
  }

  Widget _choice(IconData icon,String title,String subtitle,VoidCallback? tap)=>Expanded(child:InkWell(
    onTap:tap,borderRadius:BorderRadius.circular(16),
    child:Container(padding:const EdgeInsets.symmetric(vertical:14,horizontal:4),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF38205B),Color(0xFF1B102D)]),borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0x99C084FC))),
      child:Column(children:[Icon(icon,color:_gold,size:26),const SizedBox(height:6),Text(title,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:10)),Text(subtitle,style:const TextStyle(color:Colors.white60,fontSize:9))]),
    ),
  ));
  String _title(String t)=>t=='ludo'?'لودو • Ludo':t=='jackaroo'?'جاكارو • Jackaroo':'أونو • UNO';
  IconData _icon(String t)=>t=='ludo'?Icons.casino_rounded:t=='jackaroo'?Icons.style_rounded:Icons.layers_rounded;
}

class _RoomGameScreen extends StatefulWidget {
  const _RoomGameScreen({required this.gameId,required this.userId,required this.english});
  final String gameId,userId;
  final bool english;
  @override State<_RoomGameScreen> createState()=>_RoomGameScreenState();
}

class _RoomGameScreenState extends State<_RoomGameScreen> {
  final db=Supabase.instance.client;
  final random=Random();
  bool busy=false;
  String tr(String a,String b)=>widget.english?b:a;

  List<String> unoDeck(){
    const colors=['R','G','B','Y'];final cards=<String>[];
    for(final c in colors){for(var n=0;n<=9;n++){cards.add(c+n.toString());if(n>0)cards.add(c+n.toString());}for(final s in ['S','V','D2']){cards.add(c+s);cards.add(c+s);}}
    for(var i=0;i<4;i++){cards.add('W');cards.add('W4');}
    return cards;
  }

  Map<String,dynamic> initial(String type,List<String> ids){
    if(type=='ludo')return {'players':ids.map((id)=>{'user_id':id,'tokens':[-1,-1,-1,-1]}).toList(),'dice':null,'winner':null};
    if(type=='jackaroo'){final deck=List<int>.generate(52,(i)=>(i%13)+1)..shuffle(random);return {'players':ids.map((id)=>{'user_id':id,'marbles':[-1,-1,-1,-1],'hand':<int>[]}).toList(),'deck':deck,'discard':<int>[],'card':null,'drawn':false,'winner':null};}
    final deck=unoDeck()..shuffle(random);final hands=<String,dynamic>{};
    for(final id in ids){hands[id]=List<String>.generate(7,(_)=>deck.removeLast());}
    final first=deck.removeLast();
    return {'players':ids,'hands':hands,'deck':deck,'discard':[first],'color':first.startsWith('W')?'R':first[0],'direction':1,'winner':null};
  }

  Future<void> start(Map<String,dynamic> game,List<Map<String,dynamic>> players)async{
    if(busy||players.length<2)return;setState(()=>busy=true);
    try{final ids=players.map((p)=>p['user_id'].toString()).toList();await db.rpc('start_room_game',params:{'p_game_id':widget.gameId,'p_initial_state':initial(game['game_type'].toString(),ids)});}
    catch(e){toast(friendly(e));}finally{if(mounted)setState(()=>busy=false);}
  }

  int next(Map<String,dynamic> game,int turn){final st=game['state'] as Map?;final ps=(st?['players'] as List?)??const [];final count=ps.isEmpty?4:ps.length;final dir=(st?['direction'] as num?)?.toInt()??1;return (turn+dir+count)%count;}
  Future<void> submit(Map<String,dynamic> state,int turn,{String status='playing'})async{
    await db.rpc('submit_room_game_state',params:{'p_game_id':widget.gameId,'p_state':state,'p_next_turn':turn,'p_status':status});
  }
  Future<void> roll(Map<String,dynamic> state,int turn)async{await submit({...state,'dice':random.nextInt(6)+1},turn);}
  Future<void> passLudo(Map<String,dynamic> state,int turn,Map<String,dynamic> game)async{
    await submit({...state,'dice':null},next(game,turn));
  }

  Future<void> moveLudo(Map<String,dynamic> state,int turn,int token,Map<String,dynamic> game)async{
    final dice=(state['dice'] as num?)?.toInt();if(dice==null)return;
    final ps=List<Map<String,dynamic>>.from((state['players'] as List).map((p)=>Map<String,dynamic>.from(p)));
    final me=ps.indexWhere((p)=>p['user_id']==widget.userId);if(me<0)return;
    final ts=List<int>.from(ps[me]['tokens'] as List);final old=ts[token];
    if(old<0&&dice!=6){toast(tr('تحتاج ٦ لإخراج الحجر.','You need a 6 to leave base.'));return;}
    final pos=old<0?0:old+dice;if(pos>57)return;ts[token]=pos;
    const safe={0,8,13,21,26,34,39,47};
    if(pos<52){final global=(pos+me*13)%52;if(!safe.contains(global)){
      for(var p=0;p<ps.length;p++){if(p==me)continue;final enemy=List<int>.from(ps[p]['tokens'] as List);for(var t=0;t<enemy.length;t++){final ep=enemy[t];if(ep>=0&&ep<52&&(ep+p*13)%52==global)enemy[t]=-1;}ps[p]['tokens']=enemy;}
    }}
    ps[me]['tokens']=ts;
    final won=ts.every((p)=>p==57);await submit({...state,'players':ps,'dice':null,'winner':won?widget.userId:null},won?turn:(dice==6?turn:next(game,turn)),status:won?'finished':'playing');
  }
  Future<String?> chooseUnoColor() async {
    return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      backgroundColor:const Color(0xFF1B102D),
      title:Text(tr('اختار اللون','Choose a color'),style:const TextStyle(color:Colors.white)),
      content:Wrap(spacing:10,children:[
        for(final entry in const {'R':Color(0xFFD9364F),'G':Color(0xFF169B62),'B':Color(0xFF2466D1),'Y':Color(0xFFE0AE21)}.entries)
          InkWell(onTap:()=>Navigator.pop(ctx,entry.key),child:Container(width:48,height:48,decoration:BoxDecoration(color:entry.value,borderRadius:BorderRadius.circular(12),border:Border.all(color:Colors.white,width:2))))
      ]),
    ));
  }

  Future<void> drawJack(Map<String,dynamic> state,int turn)async{
    if(state['drawn']==true)return;
    final deck=List<int>.from(state['deck'] as List);final discard=List<int>.from(state['discard'] as List);
    if(deck.isEmpty){if(discard.isEmpty)return;deck.addAll(discard);deck.shuffle(random);discard.clear();}
    final ps=List<Map<String,dynamic>>.from((state['players'] as List).map((p)=>Map<String,dynamic>.from(p)));
    final me=ps.indexWhere((p)=>p['user_id']==widget.userId);final hand=List<int>.from(ps[me]['hand'] as List)..add(deck.removeLast());ps[me]['hand']=hand;
    await submit({...state,'players':ps,'deck':deck,'discard':discard,'card':null,'drawn':true},turn);
  }

  Future<void> selectJackCard(Map<String,dynamic> state,int turn,int card)async{
    final ps=List<Map<String,dynamic>>.from((state['players'] as List).map((p)=>Map<String,dynamic>.from(p)));
    final me=ps.indexWhere((p)=>p['user_id']==widget.userId);
    if(!(ps[me]['hand'] as List).contains(card))return;
    await submit({...state,'card':card},turn);
  }

  Future<void> passJack(Map<String,dynamic> state,int turn,Map<String,dynamic> game)async{
    final card=(state['card'] as num?)?.toInt();if(card==null)return;
    final ps=List<Map<String,dynamic>>.from((state['players'] as List).map((p)=>Map<String,dynamic>.from(p)));
    final me=ps.indexWhere((p)=>p['user_id']==widget.userId);final hand=List<int>.from(ps[me]['hand'] as List)..remove(card);ps[me]['hand']=hand;
    final discard=List<int>.from(state['discard'] as List)..add(card);
    await submit({...state,'players':ps,'discard':discard,'card':null,'drawn':false},next(game,turn));
  }
  Future<List<int>?> _chooseJackarooSplit(List<int> marbles,int firstToken)async{
    final available=List.generate(4,(i)=>i).where((i)=>i!=firstToken&&marbles[i]>=0&&marbles[i]<52).toList();
    if(available.isEmpty){toast(tr('تحتاج حجر ثاني على المسار حتى تقسّم السبعة.','You need another marble on the track to split seven.'));return null;}
    var secondToken=available.first;var firstSteps=3;
    return showDialog<List<int>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      backgroundColor:const Color(0xFF1B102D),
      title:Text(tr('قسّم السبعة بين حجرين','Split seven between two marbles'),style:const TextStyle(color:Colors.white)),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButton<int>(value:secondToken,dropdownColor:_surface,style:const TextStyle(color:Colors.white),items:List.generate(4,(i)=>i).where((i)=>i!=firstToken&&marbles[i]>=0&&marbles[i]<52).map((i)=>DropdownMenuItem(value:i,child:Text(tr('الحجر ${i+1}','Marble ${i+1}')))).toList(),onChanged:(v){if(v!=null)setDialog(()=>secondToken=v);}),
        Text(tr('الحركة الأولى: $firstSteps والثانية: ${7-firstSteps}','First move: $firstSteps, second: ${7-firstSteps}'),style:const TextStyle(color:Colors.white70)),
        Slider(value:firstSteps.toDouble(),min:1,max:6,divisions:5,onChanged:(v)=>setDialog(()=>firstSteps=v.round())),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('إلغاء','Cancel'))),FilledButton(onPressed:()=>Navigator.pop(ctx,[secondToken,firstSteps]),child:Text(tr('تأكيد','Apply')))],
    )));
  }

  Future<List<int>?> _chooseJackarooTarget(List<Map<String,dynamic>> players,int myIndex)async{
    final options=<List<int>>[];
    for(var p=0;p<players.length;p++){if(p==myIndex)continue;final marbles=List<int>.from(players[p]['marbles'] as List);for(var t=0;t<marbles.length;t++){if(marbles[t]>=0&&marbles[t]<52)options.add([p,t]);}}
    if(options.isEmpty)return null;
    return showDialog<List<int>>(context:context,builder:(ctx)=>AlertDialog(
      backgroundColor:const Color(0xFF1B102D),title:Text(tr('اختار الحجر المنافس','Choose an opponent marble'),style:const TextStyle(color:Colors.white)),
      content:Column(mainAxisSize:MainAxisSize.min,children:options.map((o)=>ListTile(title:Text(tr('لاعب ${o[0]+1} • حجر ${o[1]+1}','Player ${o[0]+1} • Marble ${o[1]+1}'),style:const TextStyle(color:Colors.white)),onTap:()=>Navigator.pop(ctx,o))).toList()),
    ));
  }

  Future<void> moveJack(Map<String,dynamic> state,int turn,int token,Map<String,dynamic> game)async{
    final card=(state['card'] as num?)?.toInt();if(card==null)return;
    final ps=List<Map<String,dynamic>>.from((state['players'] as List).map((p)=>Map<String,dynamic>.from(p)));
    final me=ps.indexWhere((p)=>p['user_id']==widget.userId);final ms=List<int>.from(ps[me]['marbles'] as List);final old=ms[token];
    if(card==11){
      if(old<0||old>=52){toast(tr('لازم يكون حجرك على المسار حتى تبدّل.','Your marble must be on the track to swap.'));return;}
      final target=await _chooseJackarooTarget(ps,me);if(target==null)return;
      final other=List<int>.from(ps[target[0]]['marbles'] as List);final otherPos=other[target[1]];if(otherPos<0||otherPos>=52)return;
      ms[token]=otherPos;other[target[1]]=old;ps[me]['marbles']=ms;ps[target[0]]['marbles']=other;
    }else if(card==7){
      if(old<0||old>=52){toast(tr('حجر التقسيم لازم يكون على المسار.','The first marble must be on the track to split.'));return;}
      final split=await _chooseJackarooSplit(ms,token);if(split==null)return;
      final otherToken=split[0],firstSteps=split[1],secondSteps=7-firstSteps;
      final other=List<int>.from(ms);if(other[otherToken]<0||other[otherToken]>=52||old+firstSteps>57||other[otherToken]+secondSteps>57){toast(tr('التقسيم يتجاوز نهاية المسار أو يستخدم حجراً غير متاح.','That split exceeds the track or uses an unavailable marble.'));return;}
      ms[token]=old+firstSteps;ms[otherToken]+=secondSteps;ps[me]['marbles']=ms;
    }else{
      if(old<0&&card!=1&&card!=13){toast(tr('تحتاج آس أو ملك لإدخال الحجر.','You need an Ace or King to enter.'));return;}
      final steps=card==4?-4:card;
      final pos=old<0?0:old+steps;
      if(pos<0||pos>57){toast(tr('الحركة غير ممكنة بهذا الحجر.','That move is not possible for this marble.'));return;}
      ms[token]=pos;ps[me]['marbles']=ms;
    }
    final hand=List<int>.from(ps[me]['hand'] as List)..remove(card);ps[me]['hand']=hand;
    final discard=List<int>.from(state['discard'] as List)..add(card);
    final won=ms.every((p)=>p>=57);await submit({...state,'players':ps,'discard':discard,'card':null,'drawn':false,'winner':won?widget.userId:null},won?turn:next(game,turn),status:won?'finished':'playing');
  }
  Future<void> drawUno(Map<String,dynamic> state,int turn,Map<String,dynamic> game)async{
    final deck=List<String>.from(state['deck'] as List);final discard=List<String>.from(state['discard'] as List);
    if(deck.isEmpty){if(discard.length<2)return;final top=discard.removeLast();deck.addAll(discard);deck.shuffle(random);discard..clear()..add(top);}
    final ids=List<String>.from(state['players'] as List);final hands=Map<String,dynamic>.from(state['hands'] as Map);
    final hand=List<String>.from(hands[ids[turn]] as List)..add(deck.removeLast());hands[ids[turn]]=hand;
    await submit({...state,'hands':hands,'deck':deck,'discard':discard},next(game,turn));
  }
  Future<void> playUno(Map<String,dynamic> state,int turn,String card,Map<String,dynamic> game)async{
    final ids=List<String>.from(state['players'] as List);final id=ids[turn];final hands=Map<String,dynamic>.from(state['hands'] as Map);
    final hand=List<String>.from(hands[id] as List);if(!hand.contains(card))return;
    final discard=List<String>.from(state['discard'] as List);final top=discard.last;final color=state['color'].toString();
    if(!(card.startsWith('W')||card[0]==color||card.substring(1)==top.substring(1))){toast(tr('الورقة لا تطابق اللون أو الرمز.','Card must match color or symbol.'));return;}
    if(card=='W4' && hand.any((c)=>!c.startsWith('W')&&c[0]==color)){toast(tr('ما تكدر تلعب +4 وعندك ورقة من نفس اللون.','You cannot play Wild +4 while holding a card of the current color.'));return;}
    final chosenColor=card.startsWith('W')?await chooseUnoColor():card[0];
    if(chosenColor==null)return;
    hand.remove(card);hands[id]=hand;discard.add(card);
    if(hand.isEmpty){await submit({...state,'hands':hands,'discard':discard,'winner':id},turn,status:'finished');return;}
    final direction=(state['direction'] as num?)?.toInt()??1;final count=ids.length;var dir=direction;var n=(turn+dir+count)%count;var penalty=0;
    if(card.endsWith('V')){dir=-dir;n=(turn+dir+count)%count;if(count==2)n=turn;}
    if(card.endsWith('S'))n=(turn+2*dir+count*2)%count;
    if(card.endsWith('D2'))penalty=2;
    if(card=='W4')penalty=4;
    if(penalty>0){
      final target=n;final targetId=ids[target];final targetHand=List<String>.from(hands[targetId] as List);final deck=List<String>.from(state['deck'] as List);
      for(var i=0;i<penalty;i++){
        if(deck.isEmpty&&discard.length>1){final topCard=discard.removeLast();deck.addAll(discard);deck.shuffle(random);discard..clear()..add(topCard);}
        if(deck.isNotEmpty)targetHand.add(deck.removeLast());
      }
      hands[targetId]=targetHand;n=(target+dir+count)%count;
      await submit({...state,'hands':hands,'discard':discard,'deck':deck,'color':chosenColor,'direction':dir},n);return;
    }
    await submit({...state,'hands':hands,'discard':discard,'color':chosenColor,'direction':dir},n);
  }

  Future<bool> _leaveGame() async {
    try { await db.rpc('leave_room_game',params:{'p_game_id':widget.gameId}); }
    catch (_) { toast(tr('تعذر إنهاء جلستك بشكل كامل.','Could not fully close your game session.')); }
    return true;
  }

  void toast(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  String friendly(Object e){final s=e.toString();if(s.contains('NOT_YOUR_TURN'))return tr('مو دورك هسه.','Not your turn.');if(s.contains('JACKAROO_REQUIRES_FOUR_PLAYERS'))return tr('جاكارو تحتاج أربعة لاعبين.','Jackaroo requires four players.');if(s.contains('INVALID_TURN_PROGRESSION'))return tr('الحركة مو حسب ترتيب الدور. حدّث الطاولة وحاول.','Turn order changed. Refresh the table and try again.');if(s.contains('ROOM_MEMBERS_ONLY'))return tr('اللعب متاح لأعضاء الروم فقط.','Only room members can play.');return tr('ما تمت الحركة. حاول مرة ثانية.','Move failed. Try again.');}
  VoidCallback? run(Future<void> Function() action){if(busy)return null;return ()async{setState(()=>busy=true);try{await action();}catch(e){toast(friendly(e));}finally{if(mounted)setState(()=>busy=false);}};}

  @override Widget build(BuildContext context){
    final gs=db.from('room_games').stream(primaryKey:['id']).eq('id',widget.gameId);
    final ps=db.from('room_game_players').stream(primaryKey:['id']).eq('game_id',widget.gameId).order('seat_no');
    return WillPopScope(onWillPop:_leaveGame,child:Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:const Color(0xFF090316),appBar:AppBar(backgroundColor:const Color(0xFF170A2E),title:Text(tr('طاولة اللعبة','Game table')),actions:[IconButton(tooltip:tr('تحديث الاتصال','Reconnect'),onPressed:()=>setState((){}),icon:const Icon(Icons.refresh_rounded,color:_gold))]),
      body:StreamBuilder<List<Map<String,dynamic>>>(stream:gs,builder:(context,g){
        if(g.hasError)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(tr('انقطع الاتصال بالطاولة.','Connection to the table was interrupted.'),style:const TextStyle(color:Colors.white70)),const SizedBox(height:10),FilledButton.icon(onPressed:()=>setState((){}),icon:const Icon(Icons.refresh_rounded),label:Text(tr('إعادة الاتصال','Reconnect')))]));
        if(!g.hasData||g.data!.isEmpty)return const Center(child:CircularProgressIndicator(color:_gold));
        final game=g.data!.first;final type=game['game_type'].toString();final state=Map<String,dynamic>.from(game['state'] as Map? ?? const {});
        final status=game['status'].toString();final turn=(game['current_turn'] as num?)?.toInt()??0;
        return StreamBuilder<List<Map<String,dynamic>>>(stream:ps,builder:(context,p){
          final players=[...(p.data??const <Map<String,dynamic>>[])]..sort((a,b)=>(a['seat_no'] as num).compareTo(b['seat_no'] as num));
          final my=players.indexWhere((x)=>x['user_id']==widget.userId);final myTurn=status=='playing'&&my==turn;final host=game['host_id']==widget.userId;
          return ListView(padding:const EdgeInsets.all(16),children:[
            Container(padding:const EdgeInsets.all(15),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF442078),Color(0xFF180C2B)]),borderRadius:BorderRadius.circular(18),border:Border.all(color:_gold.withOpacity(.6))),
              child:Row(children:[Icon(type=='ludo'?Icons.casino_rounded:type=='jackaroo'?Icons.style_rounded:Icons.layers_rounded,color:_gold,size:30),const SizedBox(width:10),Expanded(child:Text(type=='ludo'?'لودو • Ludo':type=='jackaroo'?'جاكارو • Jackaroo':'أونو • UNO',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:17))),Text(players.length.toString()+'/4',style:const TextStyle(color:_gold))])),
            const SizedBox(height:12),
            Wrap(spacing:6,children:players.map((x)=>Chip(label:Text(x['user_id']==widget.userId?tr('أنت','You'):x['user_id'].toString().substring(0,8),style:const TextStyle(color:Colors.white,fontSize:10)),backgroundColor:_surface,side:BorderSide(color:x['seat_no']==turn&&status=='playing'?_gold:Colors.white24))).toList()),
            if(status=='waiting')...[
              Text(tr('بانتظار انضمام اللاعبين','Waiting for players'),style:const TextStyle(color:Colors.white70)),
              if(host)FilledButton(onPressed:players.length>=2&&!busy&&(type!='jackaroo'||players.length==4)?()=>start(game,players):null,child:Text(tr('ابدأ المباراة','Start match'))),
              if(host&&type=='jackaroo'&&players.length<4)Text(tr('جاكارو تحتاج ٤ لاعبين حتى تبدأ.','Jackaroo requires exactly 4 players.'),style:const TextStyle(color:Colors.white60,fontSize:11)),
            ]else if(status=='playing')...[
              const SizedBox(height:12),
              Text(myTurn?tr('دورك!','Your turn!'):tr('الدور على لاعب آخر','Another player is playing'),style:TextStyle(color:myTurn?_gold:Colors.white70,fontWeight:FontWeight.w900,fontSize:16)),
              const SizedBox(height:12),
              if(type=='ludo')_ludo(state,turn,myTurn,game)
              else if(type=='jackaroo')_jack(state,turn,myTurn,game)
              else _uno(state,turn,myTurn,game),
            ]else Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:_surface,borderRadius:BorderRadius.circular(15)),child:Text(state['ended_reason']=='player_left'?tr('انتهت المباراة لأن أحد اللاعبين غادر الطاولة.','The match ended because a player left the table.'):tr('انتهت المباراة. الفائز: ','Match finished. Winner: ')+(state['winner']?.toString().substring(0,8)??'—'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900))),
          ]);
        });
      }),
    )));
  }

  Widget panel(List<Widget> children)=>Container(padding:const EdgeInsets.all(15),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF2A1745),Color(0xFF140B24)]),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0x88C084FC))),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children));

  Widget _ludo(Map<String,dynamic> s,int turn,bool mine,Map<String,dynamic> game){
    final ps=List<Map<String,dynamic>>.from((s['players'] as List).map((x)=>Map<String,dynamic>.from(x)));final me=ps.indexWhere((x)=>x['user_id']==widget.userId);final dice=(s['dice'] as num?)?.toInt();
    const playerColors=[Color(0xFFE34D63),Color(0xFF38C98A),Color(0xFF4C8DFF),Color(0xFFFFD34D)];
    final rolledDice=dice??0;
    final canMove=dice!=null&&List<int>.from(ps[me]['tokens'] as List).any((pos)=>pos<0?rolledDice==6:pos+rolledDice<=57);
    return panel([Text(tr('لوحة لودو','Ludo board'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),
      for(var p=0;p<ps.length;p++)Container(margin:const EdgeInsets.only(top:7),padding:const EdgeInsets.all(9),decoration:BoxDecoration(color:Colors.black26,borderRadius:BorderRadius.circular(12)),child:Row(children:[
        Container(width:9,height:34,decoration:BoxDecoration(color:playerColors[p%4],borderRadius:BorderRadius.circular(6))),const SizedBox(width:8),
        Expanded(child:Wrap(spacing:7,runSpacing:5,children:List.generate(4,(i){final pos=(ps[p]['tokens'] as List)[i] as int;return Container(width:37,height:34,alignment:Alignment.center,decoration:BoxDecoration(color:playerColors[p%4].withOpacity(.18),borderRadius:BorderRadius.circular(8),border:Border.all(color:playerColors[p%4].withOpacity(.7))),child:Text(pos<0?'🏠':pos==57?'🏁':pos.toString(),style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w900)));}))),
      ])),
      const SizedBox(height:10),Text(tr('الزهر','Dice'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),Center(child:Text(dice?.toString()??'🎲',style:const TextStyle(color:Colors.white,fontSize:44,fontWeight:FontWeight.w900))),
      if(mine&&dice==null)FilledButton(onPressed:run(()=>roll(s,turn)),child:Text(tr('ارمِ الزهر','Roll dice'))),
      if(mine&&dice!=null&&canMove)Wrap(spacing:6,children:List.generate(4,(i)=>ActionChip(label:Text((i+1).toString()+': '+ps[me]['tokens'][i].toString()),onPressed:run(()=>moveLudo(s,turn,i,game)),backgroundColor:_gold.withOpacity(.2),labelStyle:const TextStyle(color:Colors.white)))),
      if(mine&&dice!=null&&!canMove)FilledButton(onPressed:run(()=>passLudo(s,turn,game)),child:Text(tr('ماكو حركة ممكنة، مرّر الدور','No legal move, pass turn'))),
    ]);
  }
  Widget _jack(Map<String,dynamic> s,int turn,bool mine,Map<String,dynamic> game){
    final ps=List<Map<String,dynamic>>.from((s['players'] as List).map((x)=>Map<String,dynamic>.from(x)));final me=ps.indexWhere((x)=>x['user_id']==widget.userId);if(me<0)return const SizedBox.shrink();final card=(s['card'] as num?)?.toInt();
    final hand=List<int>.from(ps[me]['hand'] as List);final drawn=s['drawn']==true;
    return panel([Text(tr('لوحة جاكارو','Jackaroo board'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),
      for(var p=0;p<ps.length;p++)Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Text(tr('لاعب ${p+1}: ','Player ${p+1}: ')+(ps[p]['marbles'] as List).join(' • ')+tr(' | أوراق: ',' | Cards: ')+(ps[p]['hand'] as List).length.toString(),style:TextStyle(color:p==me?_gold:Colors.white70,fontSize:11))),
      Text(tr('أحجارك: ','Your marbles: ')+(ps[me]['marbles'] as List).join(' • '),style:const TextStyle(color:Colors.white)),
      if(mine&&card==null)...[
        Text(tr('أوراقك:','Your cards:'),style:const TextStyle(color:Colors.white70)),
        Wrap(spacing:6,children:hand.map((v)=>ActionChip(label:Text(v.toString(),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),onPressed:drawn?run(()=>selectJackCard(s,turn,v)):null,backgroundColor:_gold.withOpacity(.2))).toList()),
        if(!drawn)FilledButton(onPressed:run(()=>drawJack(s,turn)),child:Text(tr('اسحب ورقة','Draw card'))),
        if(drawn)Text(tr('اختار ورقة من يدك حتى تنفذ الحركة.','Choose a card from your hand to play.'),style:const TextStyle(color:Colors.white54,fontSize:11)),
      ],
      if(mine&&card!=null)...[
        Text(tr('الورقة المختارة: $card','Selected card: $card'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),
        Wrap(spacing:6,children:List.generate(4,(i)=>ActionChip(label:Text((i+1).toString()),onPressed:run(()=>moveJack(s,turn,i,game)),backgroundColor:_gold.withOpacity(.2),labelStyle:const TextStyle(color:Colors.white)))),
        TextButton(onPressed:run(()=>passJack(s,turn,game)),child:Text(tr('تخلص من الورقة ومرّر الدور','Discard card and pass turn'))),
      ],
    ]);
  }
  Widget _uno(Map<String,dynamic> s,int turn,bool mine,Map<String,dynamic> game){
    final ids=List<String>.from(s['players'] as List);final hands=s['hands'] as Map;final hand=List<String>.from(hands[widget.userId] as List? ?? const []);final discard=List<String>.from(s['discard'] as List);final top=discard.last;
    final color=s['color'].toString();final shade=color=='R'?const Color(0xFFD9364F):color=='G'?const Color(0xFF169B62):color=='B'?const Color(0xFF2466D1):color=='Y'?const Color(0xFFE0AE21):_purple;
    return panel([Text(tr('الورقة الحالية','Current card'),style:const TextStyle(color:_gold,fontWeight:FontWeight.w900)),Center(child:Container(width:80,height:112,alignment:Alignment.center,decoration:BoxDecoration(color:shade,borderRadius:BorderRadius.circular(13),border:Border.all(color:Colors.white,width:2)),child:Text(top,style:const TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w900)))),
      const SizedBox(height:12),Text(tr('أوراقك','Your cards'),style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
      Wrap(spacing:5,runSpacing:5,children:hand.map((c)=>ActionChip(label:Text(c,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),backgroundColor:c.startsWith('W')?_purple:(c[0]=='R'?const Color(0xFFD9364F):c[0]=='G'?const Color(0xFF169B62):c[0]=='B'?const Color(0xFF2466D1):const Color(0xFFE0AE21)),onPressed:mine?run(()=>playUno(s,turn,c,game)):null)).toList()),
      if(mine)FilledButton.icon(onPressed:run(()=>drawUno(s,turn,game)),icon:const Icon(Icons.add),label:Text(tr('اسحب ورقة','Draw card'))),
      Text(tr('الأوراق المتبقية: ','Cards remaining: ')+ids.map((id)=>((hands[id] as List).length).toString()).join(' / '),style:const TextStyle(color:Colors.white54,fontSize:10)),
      if(hand.length==1)const Text('UNO!',style:TextStyle(color:_gold,fontSize:24,fontWeight:FontWeight.w900)),
    ]);
  }
}
