import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/app_theme.dart';
import '../widgets/royal_avatar_frame.dart';
import 'follow_lists_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key,required this.english,required this.accountName,required this.profile,required this.progress,required this.followers,required this.following,required this.role,required this.onEdit,required this.onAssets,required this.onSupport,required this.onVip,required this.onNotifications,required this.onSettings,required this.onAdmin});
  final bool english;
  final String accountName,role;
  final Map<String,dynamic> profile,progress;
  final int followers,following;
  final VoidCallback onEdit,onAssets,onSupport,onVip,onNotifications,onSettings,onAdmin;
  static const gold=AlfredoTokens.gold,purple=AlfredoTokens.primary,muted=AlfredoTokens.textSecondary;
  String tr(String a,String b)=>english?b:a;
  @override Widget build(BuildContext context){
    final avatar=profile['avatar_url']?.toString(),cover=profile['cover_url']?.toString();
    final code=(profile['user_code']??'').toString(),bio=(profile['bio']??'').toString().trim();
    final vip=(progress['vip_level'] as num?)?.toInt()??1,level=(progress['support_level'] as num?)?.toInt()??1;
    final frame=(profile['profile_frame']??'default').toString();
    final frameColor=switch(frame){'gold'=>gold,'purple'=>purple,'diamond'=>const Color(0xFF7BD9FF),_=>vip>1?gold:purple};
    final points=(progress['support_points'] as num?)?.toInt()??0;
    return Directionality(textDirection:english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
      backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:CustomScrollView(physics:const BouncingScrollPhysics(parent:AlwaysScrollableScrollPhysics()),slivers:[
        SliverAppBar(pinned:true,expandedHeight:205,backgroundColor:Theme.of(context).scaffoldBackgroundColor,
          title:Text(tr('ملفي الشخصي','My profile'),style:const TextStyle(fontWeight:FontWeight.w900)),
          actions:[IconButton(onPressed:onSettings,icon:const Icon(Icons.settings_outlined,color:gold))],
          flexibleSpace:FlexibleSpaceBar(background:Stack(fit:StackFit.expand,children:[
            if(cover!=null&&cover.isNotEmpty)Image.network(cover,fit:BoxFit.cover,errorBuilder:(_,__,___)=>_cover())else _cover(),
            DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.black12,const Color(0xD9080410),Theme.of(context).scaffoldBackgroundColor],stops:const [0,.6,1]))),
            Positioned(top:76,right:20,child:Container(padding:const EdgeInsets.symmetric(horizontal:11,vertical:7),decoration:BoxDecoration(color:const Color(0xCC10091B),borderRadius:BorderRadius.circular(22),border:Border.all(color:gold.withOpacity(.6))),child:Row(children:[const Icon(Icons.auto_awesome,color:gold,size:14),const SizedBox(width:6),Text(tr('مساحتك الخاصة','YOUR ALFREDO SPACE'),style:const TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w800))]))),
          ]))),
        SliverToBoxAdapter(child:Transform.translate(offset:const Offset(0,-32),child:Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            GestureDetector(onTap:onEdit,child:Container(padding:const EdgeInsets.all(4),decoration:BoxDecoration(shape:BoxShape.circle,color:Theme.of(context).scaffoldBackgroundColor,border:Border.all(color:frameColor,width:2),boxShadow:[BoxShadow(color:frameColor.withOpacity(.3),blurRadius:20)]),child:RoyalAvatarFrame(size:100,accent:frameColor,child:avatar!=null&&avatar.isNotEmpty?Image.network(avatar,width:100,height:100,fit:BoxFit.cover,errorBuilder:(_,__,___)=>_avatar()):_avatar()))),
            const Spacer(),Padding(padding:const EdgeInsets.only(bottom:8),child:FilledButton.tonalIcon(onPressed:onEdit,icon:const Icon(Icons.edit_rounded,size:17),label:Text(tr('تعديل الملف','Edit profile')),style:FilledButton.styleFrom(foregroundColor:gold,backgroundColor:purple.withOpacity(.18),side:BorderSide(color:gold.withOpacity(.5))))),
          ]),
          const SizedBox(height:10),Text(accountName,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900)),
          const SizedBox(height:7),Row(children:[
            InkWell(onTap:code.isEmpty?null:()async{await Clipboard.setData(ClipboardData(text:code));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم نسخ رقم العضوية','Member ID copied'))));},borderRadius:BorderRadius.circular(20),child:Container(padding:const EdgeInsets.symmetric(horizontal:11,vertical:6),decoration:BoxDecoration(color:purple.withOpacity(.12),borderRadius:BorderRadius.circular(20),border:Border.all(color:purple.withOpacity(.4))),child:Row(children:[const Icon(Icons.copy_rounded,size:12,color:gold),const SizedBox(width:6),Text('ID: '+code,style:const TextStyle(fontSize:11,color:muted)),const SizedBox(width:5),const Icon(Icons.verified_rounded,size:14,color:gold)]))),
            const Spacer(),_vip(vip),
          ]),
          const SizedBox(height:12),Text(bio.isEmpty?tr('أضف نبذة قصيرة تعرّف بيك.','Add a short bio to introduce yourself.'):bio,style:const TextStyle(color:muted,fontSize:13,height:1.6)),
          const SizedBox(height:18),Row(children:[
            Expanded(child:_stat(context,followers.toString(),tr('المتابعون','Followers'),Icons.people_alt_rounded,()=>_openFollows(context,true))),
            const SizedBox(width:8),Expanded(child:_stat(context,following.toString(),tr('أتابع','Following'),Icons.person_add_alt_1_rounded,()=>_openFollows(context,false))),
            const SizedBox(width:8),Expanded(child:_stat(context,(progress['vip_points']??0).toString(),tr('نقاطي','My points'),Icons.stars_rounded,onVip)),
          ]),
          const SizedBox(height:18),_level(level,points),const SizedBox(height:22),
          _section(tr('مساحتي','My space'),tr('حسابك ومقتنياتك','Account and collection')),const SizedBox(height:12),
          GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:3,mainAxisSpacing:10,crossAxisSpacing:10,childAspectRatio:1.02,children:[
            _shortcut(context,Icons.inventory_2_rounded,tr('ممتلكاتي','My assets'),onAssets),
            _shortcut(context,Icons.workspace_premium_rounded,'VIP',onVip),
            _shortcut(context,Icons.support_agent_rounded,tr('الدعم','Support'),onSupport),
            _shortcut(context,Icons.notifications_active_outlined,tr('الإشعارات','Notifications'),onNotifications),
            _shortcut(context,Icons.settings_rounded,tr('الإعدادات','Settings'),onSettings),
            _shortcut(context,Icons.person_add_alt_1_rounded,tr('دعوة صديق','Invite friend'),()async{final invite=code.isEmpty?'ALFREDO':'ALFREDO-'+code;await Clipboard.setData(ClipboardData(text:invite));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('تم نسخ رمز الدعوة: '+invite,'Invite code copied: '+invite))));}),
          ]),
          if(role=='support'||role=='admin'||role=='super_admin')...[
            const SizedBox(height:20),_section(tr('الإدارة','Administration'),tr('أدوات فريق الإدارة','Staff tools')),const SizedBox(height:10),
            _wide(context,tr('لوحة الإدارة','Admin panel'),tr('إدارة الأعضاء والبلاغات والرومات','Manage members, reports and rooms'),Icons.admin_panel_settings_rounded,onAdmin),
          ],
          const SizedBox(height:44),
        ])))),
      ]),
    ));
  }
  Widget _cover()=>Container(decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF54227D),Color(0xFF211033),Color(0xFF090610)])),child:Stack(children:[Positioned(top:30,left:25,child:Icon(Icons.auto_awesome,size:76,color:gold.withOpacity(.12))),Positioned(bottom:38,right:32,child:Icon(Icons.graphic_eq_rounded,size:90,color:Colors.white.withOpacity(.08)))]));
  Widget _avatar()=>Container(width:100,height:100,color:const Color(0xFF25133B),alignment:Alignment.center,child:const Icon(Icons.person_rounded,color:gold,size:48));
  Widget _vip(int n)=>Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:7),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF704516),Color(0xFF24152B),Color(0xFF704516)]),borderRadius:BorderRadius.circular(12),border:Border.all(color:gold.withOpacity(.85))),child:Row(children:[const Icon(Icons.workspace_premium_rounded,color:gold,size:17),const SizedBox(width:6),Text('VIP '+n.toString(),style:const TextStyle(color:gold,fontWeight:FontWeight.w900,fontSize:12))]));
  Widget _stat(BuildContext c,String value,String label,IconData icon,VoidCallback tap)=>Material(color:Theme.of(c).colorScheme.surface,borderRadius:BorderRadius.circular(17),child:InkWell(onTap:tap,borderRadius:BorderRadius.circular(17),child:Container(padding:const EdgeInsets.symmetric(vertical:13,horizontal:4),decoration:BoxDecoration(borderRadius:BorderRadius.circular(17),border:Border.all(color:gold.withOpacity(.22))),child:Column(children:[Icon(icon,color:gold,size:20),const SizedBox(height:7),Text(value,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),const SizedBox(height:3),Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:muted,fontSize:10))]))));
  Widget _level(int level,int points)=>Container(width:double.infinity,padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(colors:[Color(0xFF28133D),Color(0xFF110B1C)]),border:Border.all(color:purple.withOpacity(.5))),child:Column(children:[
    Row(children:[const Icon(Icons.diamond_rounded,color:gold,size:28),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(tr('مستوى الدعم '+level.toString(),'Support level '+level.toString()),style:const TextStyle(fontWeight:FontWeight.w900)),Text(tr('تقدّمك نحو المستوى التالي','Progress to next level'),style:const TextStyle(color:muted,fontSize:10))])),Text(points.toString()+' XP',style:const TextStyle(color:gold,fontWeight:FontWeight.w900,fontSize:12))]),
    const SizedBox(height:13),ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:(points%2500)/2500,minHeight:9,backgroundColor:Colors.white12,color:purple)),
    const SizedBox(height:7),Text((points%2500).toString()+' / 2500 XP',style:const TextStyle(color:muted,fontSize:10)),
  ]));
  Widget _section(String title,String subtitle)=>Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),const SizedBox(height:3),Text(subtitle,style:const TextStyle(color:muted,fontSize:10))])),const Icon(Icons.auto_awesome,color:gold,size:18)]);
  Widget _shortcut(BuildContext c,IconData icon,String label,VoidCallback tap)=>Material(color:Theme.of(c).colorScheme.surface,borderRadius:BorderRadius.circular(18),child:InkWell(onTap:tap,borderRadius:BorderRadius.circular(18),child:Container(padding:const EdgeInsets.all(9),decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),border:Border.all(color:purple.withOpacity(.28))),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Container(width:42,height:42,decoration:BoxDecoration(shape:BoxShape.circle,color:purple.withOpacity(.14)),child:Icon(icon,color:gold,size:21)),const SizedBox(height:8),Text(label,textAlign:TextAlign.center,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700))]))));
  Widget _wide(BuildContext c,String title,String sub,IconData icon,VoidCallback tap)=>Material(color:Theme.of(c).colorScheme.surface,borderRadius:BorderRadius.circular(17),child:InkWell(onTap:tap,borderRadius:BorderRadius.circular(17),child:ListTile(leading:Icon(icon,color:gold),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text(sub,style:const TextStyle(color:muted,fontSize:11)),trailing:const Icon(Icons.chevron_right_rounded,color:gold))));
  Future<void> _openFollows(BuildContext c,bool showFollowers)async{await Navigator.push(c,MaterialPageRoute(builder:(_)=>FollowListsScreen(english:english,initialFollowers:showFollowers)));}
}
