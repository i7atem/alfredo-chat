import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/app_data_service.dart';
import '../services/app_theme.dart';
import 'create_post_screen.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.english});
  final bool english;
  @override State<CommunityScreen> createState()=>_CommunityScreenState();
}
class _CommunityScreenState extends State<CommunityScreen> {
  final data=AppDataService.instance;
  List<Map<String,dynamic>> posts=[],banners=[];
  bool loading=true;
  String tr(String a,String b)=>widget.english?b:a;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    setState(()=>loading=true);
    try{final r=await Future.wait<List<Map<String,dynamic>>>([data.fetchCommunityBanners(),data.fetchPosts()]);if(mounted)setState((){banners=r[0];posts=r[1];});}
    catch(e){if(mounted)_notice(e.toString(),true);}
    finally{if(mounted)setState(()=>loading=false);}
  }
  void _notice(String s,[bool error=false])=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s),backgroundColor:error?Theme.of(context).colorScheme.error:null));
  Future<void> _newPost()async{final ok=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>CreatePostScreen(english:widget.english)));if(ok==true)load();}
  Future<void> _event()async{final ok=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>CreateCommunityBannerScreen(english:widget.english)));if(ok==true)load();}
  Future<void> _comments(String id)async{
    List<Map<String,dynamic>> rows;
    try{rows=await data.fetchPostComments(id);}
    catch(e){if(mounted)_notice(tr('تعذر تحميل التعليقات. حاول مرة ثانية.','Could not load comments. Please try again.'),true);return;}
    if(!mounted)return;
    final c=TextEditingController();
    await showModalBottomSheet(context:context,isScrollControlled:true,backgroundColor:AlfredoTokens.surface,builder:(ctx)=>Padding(
      padding:EdgeInsets.fromLTRB(16,16,16,MediaQuery.of(ctx).viewInsets.bottom+16),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(tr('التعليقات','Comments'),style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)),
        ...rows.map((r)=>ListTile(title:Text((r['author']?['display_name']??'Member').toString(),style:const TextStyle(color:AlfredoTokens.gold)),subtitle:Text(r['body'].toString(),style:const TextStyle(color:Colors.white)))),
        Row(children:[Expanded(child:TextField(controller:c,style:const TextStyle(color:Colors.white),decoration:InputDecoration(hintText:tr('اكتب تعليقك','Write a comment')))),IconButton(onPressed:()async{
          final body=c.text.trim();
          if(body.isEmpty){ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('اكتب تعليقك أولاً.','Write a comment first.'))));return;}
          try{await data.addPostComment(id,body);if(ctx.mounted)Navigator.pop(ctx);await load();}
          catch(e){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('تعذر إرسال التعليق. حاول مرة ثانية.','Could not send comment. Please try again.'))));}
        },icon:const Icon(Icons.send,color:AlfredoTokens.gold))])
      ])
    ));
    c.dispose();
  }
  @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(
    appBar:AppBar(title:Text(tr('ساحة المجتمع','Community')),actions:[IconButton(onPressed:_newPost,icon:const Icon(Icons.edit_square)),IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:_event,icon:const Icon(Icons.campaign),label:Text(tr('إعلان حفلة','Event banner')),backgroundColor:AlfredoTokens.primary,foregroundColor:Colors.white),
    body:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.fromLTRB(16,8,16,100),children:[
      _heading(tr('إعلانات المجتمع','Community announcements'),tr('حفلات وافتتاحات وأخبار الأعضاء','Parties, openings and member news')),
      if(banners.isEmpty&&!loading)_empty(tr('ماكو إعلانات حالياً','No announcements yet')),
      ...banners.map(_banner),
      _heading(tr('منشورات تتابعهم','Following feed'),tr('آخر ما يشاركه أصدقاؤك','Latest updates from your circle')),
      if(posts.isEmpty&&!loading)_empty(tr('تابع أعضاء حتى تظهر منشوراتهم هنا','Follow members to see posts here')),
      ...posts.map(_post),
      if(loading)const Padding(padding:EdgeInsets.all(24),child:Center(child:CircularProgressIndicator()))
    ]))
  ));
  Widget _heading(String a,String b)=>Padding(padding:const EdgeInsets.only(top:16,bottom:12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),Text(b,style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.6),fontSize:11))]));
  Widget _empty(String s)=>Padding(padding:const EdgeInsets.all(20),child:Text(s,textAlign:TextAlign.center));
  Widget _banner(Map<String,dynamic> b)=>Container(margin:const EdgeInsets.only(bottom:14),clipBehavior:Clip.antiAlias,decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),color:AlfredoTokens.surface),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    SizedBox(height:190,child:Stack(fit:StackFit.expand,children:[
      Image.network(b['image_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const ColoredBox(color:AlfredoTokens.surfaceElevated,child:Icon(Icons.image_not_supported,color:Colors.white))),
      const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.transparent,Color(0xE6000000)]))),
      Positioned(left:14,right:14,bottom:14,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(b['title'].toString(),style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900)),Text((b['caption']??'').toString(),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white))]))
    ])),
    Padding(padding:const EdgeInsets.all(13),child:Row(children:[const Icon(Icons.event,color:AlfredoTokens.gold),const SizedBox(width:5),Expanded(child:Text(DateTime.tryParse(b['event_at']?.toString()??'')?.toLocal().toString().substring(0,16)??'',style:const TextStyle(color:Colors.white70,fontSize:11))),const Icon(Icons.place,color:AlfredoTokens.gold),Flexible(child:Text((b['venue']??'').toString(),style:const TextStyle(color:Colors.white70,fontSize:11),maxLines:1,overflow:TextOverflow.ellipsis))]))
  ]));
  Widget _post(Map<String,dynamic> p){
    final author=p['author'] as Map<String,dynamic>?;final liked=p['liked_by_me']==true;
    final backgroundKey=(p['background_key']??'none').toString();
    final isDark=Theme.of(context).brightness==Brightness.dark;
    final cardColor=switch(backgroundKey){
      'gold_post'=>isDark?const Color(0xFF342719):const Color(0xFFFFF2D6),
      'purple_post'=>isDark?const Color(0xFF2B1B3B):const Color(0xFFF0E6FA),
      _=>Theme.of(context).colorScheme.surface,
    };
    return Card(color:cardColor,margin:const EdgeInsets.only(bottom:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18)),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[CircleAvatar(backgroundImage:author?['avatar_url']!=null?NetworkImage(author!['avatar_url']):null,child:author?['avatar_url']==null?const Icon(Icons.person):null),const SizedBox(width:9),Expanded(child:Text((author?['display_name']??'Member').toString(),style:const TextStyle(fontWeight:FontWeight.bold))),if(p['is_pinned']==true)const Icon(Icons.push_pin,color:AlfredoTokens.gold),if(p['author_id']==data.userId)PopupMenuButton<String>(onSelected:(v)async{try{await data.setPostPinned(p['id'].toString(),v=='pin');await load();}catch(e){_notice(tr('تعذر تحديث تثبيت المنشور.','Could not update post pin.'),true);}},itemBuilder:(_)=>[PopupMenuItem(value:p['is_pinned']==true?'unpin':'pin',child:Text(p['is_pinned']==true?tr('إلغاء التثبيت','Unpin'):tr('تثبيت في الملف','Pin to profile')))],icon:const Icon(Icons.more_vert))]),
      if((p['body']??'').toString().isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(p['body'].toString())),
      if((p['media_url']??'').toString().isNotEmpty)ClipRRect(borderRadius:BorderRadius.circular(14),child:Image.network(p['media_url'].toString(),fit:BoxFit.cover,width:double.infinity)),
      Row(children:[TextButton.icon(onPressed:()async{try{await data.togglePostLike(p['id'].toString(),liked);await load();}catch(e){_notice(tr('تعذر تحديث التفاعل. حاول مرة ثانية.','Could not update reaction. Please try again.'),true);}},icon:Icon(liked?Icons.favorite:Icons.favorite_border,color:liked?AlfredoTokens.gold:null),label:Text((p['likes_count']??0).toString())),TextButton.icon(onPressed:()=>_comments(p['id'].toString()),icon:const Icon(Icons.comment_outlined),label:Text(tr('تعليق','Comment'))),IconButton(onPressed:()async{
          final shareText=(p['body']??p['media_url']??'').toString().trim();
          if(shareText.isEmpty){_notice(tr('ماكو محتوى لنسخه.','There is no content to copy.'));return;}
          try{
            await Clipboard.setData(ClipboardData(text:shareText));
            if(mounted)_notice(tr('تم نسخ محتوى المنشور.','Post content copied.'));
          }catch(e){_notice(tr('تعذر نسخ المنشور.','Could not copy the post.'),true);}
        },tooltip:tr('نسخ المنشور','Copy post'),icon:const Icon(Icons.share_outlined))])
    ])));
  }
}

class CreateCommunityBannerScreen extends StatefulWidget {
  const CreateCommunityBannerScreen({super.key,required this.english});
  final bool english;
  @override State<CreateCommunityBannerScreen> createState()=>_CreateCommunityBannerScreenState();
}
class _CreateCommunityBannerScreenState extends State<CreateCommunityBannerScreen>{
  final title=TextEditingController(),caption=TextEditingController(),venue=TextEditingController();
  XFile? image;DateTime? date;TimeOfDay? time;bool saving=false;
  String tr(String a,String b)=>widget.english?b:a;
  Future<void> chooseImage()async{final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:86,maxWidth:1800);if(x!=null&&mounted)setState(()=>image=x);}
  Future<void> chooseDate()async{final d=await showDatePicker(context:context,initialDate:DateTime.now().add(const Duration(days:1)),firstDate:DateTime.now(),lastDate:DateTime.now().add(const Duration(days:365)));if(d!=null&&mounted)setState(()=>date=d);}
  Future<void> chooseTime()async{final t=await showTimePicker(context:context,initialTime:TimeOfDay.now());if(t!=null&&mounted)setState(()=>time=t);}
  Future<void> publish()async{
    if(title.text.trim().length<2||image==null||date==null||time==null||venue.text.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('أكمل العنوان والصورة والتاريخ والوقت والمكان.','Add title, image, date, time and venue.'))));return;}
    setState(()=>saving=true);
    try{
      final uid=Supabase.instance.client.auth.currentUser!.id;final bytes=await image!.readAsBytes();final ext=image!.name.split('.').last.toLowerCase();final safe=['jpg','jpeg','png','webp'].contains(ext)?ext:'jpg';
      final path='$uid/community-${DateTime.now().microsecondsSinceEpoch}.$safe';
      await Supabase.instance.client.storage.from('post-media').uploadBinary(path,bytes,fileOptions:FileOptions(contentType:image!.mimeType??'image/jpeg'));
      final at=DateTime(date!.year,date!.month,date!.day,time!.hour,time!.minute);
      await AppDataService.instance.createCommunityBanner(title:title.text,caption:caption.text,imageUrl:Supabase.instance.client.storage.from('post-media').getPublicUrl(path),eventAt:at,venue:venue.text);
      if(mounted)Navigator.pop(context,true);
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>saving=false);}
  }
  @override void dispose(){title.dispose();caption.dispose();venue.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('إعلان حفلة أو افتتاح','Event or opening banner'))),body:ListView(padding:const EdgeInsets.all(18),children:[
    Text(tr('بنر بصورة وكتابة واضحة','Image banner with clear text'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    TextField(controller:title,decoration:InputDecoration(labelText:tr('عنوان الإعلان','Banner title'),hintText:tr('افتتاح وكالة جديدة','New agency opening'))),
    TextField(controller:caption,maxLines:3,decoration:InputDecoration(labelText:tr('تفاصيل الإعلان','Announcement details'))),
    TextField(controller:venue,decoration:InputDecoration(labelText:tr('اسم الغرفة أو مكان الحفلة','Room or event location'))),
    OutlinedButton.icon(onPressed:chooseImage,icon:const Icon(Icons.image),label:Text(image==null?tr('اختيار صورة البنر','Choose banner image'):tr('تغيير الصورة','Change image'))),
    if(image!=null)Image.file(File(image!.path),height:180,fit:BoxFit.cover),
    Row(children:[
      Expanded(child:OutlinedButton(onPressed:chooseDate,child:Text(date==null?tr('التاريخ','Date'):'${date!.year}-${date!.month}-${date!.day}'))),
      const SizedBox(width:8),
      Expanded(child:OutlinedButton(onPressed:chooseTime,child:Text(time?.format(context)??tr('الوقت','Time')))),
    ]),
    const SizedBox(height:16),FilledButton(onPressed:saving?null:publish,child:saving?const CircularProgressIndicator():Text(tr('نشر الإعلان','Publish banner')))
  ])));
}
