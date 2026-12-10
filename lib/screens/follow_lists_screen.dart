import 'package:flutter/material.dart';
import '../services/app_data_service.dart';
class FollowListsScreen extends StatefulWidget{
 const FollowListsScreen({super.key,required this.english,required this.initialFollowers});
 final bool english,initialFollowers;
 @override State<FollowListsScreen> createState()=>_FollowListsScreenState();
}
class _FollowListsScreenState extends State<FollowListsScreen> with SingleTickerProviderStateMixin{
 late final TabController tabs;final data=AppDataService.instance;
 List<Map<String,dynamic>> followers=[],following=[];bool loading=true;
 String tr(String a,String b)=>widget.english?b:a;
 @override void initState(){super.initState();tabs=TabController(length:2,vsync:this,initialIndex:widget.initialFollowers?0:1);load();}
 Future<void> load()async{setState(()=>loading=true);try{final r=await Future.wait([data.fetchFollowMembers(followers:true),data.fetchFollowMembers(followers:false)]);if(mounted)setState((){followers=r[0];following=r[1];});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>loading=false);}}
 @override void dispose(){tabs.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('المتابعون والمتابَعون','Followers & Following')),bottom:TabBar(controller:tabs,tabs:[Tab(text:'${tr('المتابعون','Followers')} (${followers.length})'),Tab(text:'${tr('أتابعهم','Following')} (${following.length})')])),body:loading?const Center(child:CircularProgressIndicator()):TabBarView(controller:tabs,children:[_list(followers),_list(following)])));
 Widget _list(List<Map<String,dynamic>> rows)=>rows.isEmpty?Center(child:Text(tr('القائمة فارغة حالياً','This list is empty'))):RefreshIndicator(onRefresh:load,child:ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(c,i){final p=rows[i];final url=p['avatar_url']?.toString();return ListTile(leading:CircleAvatar(backgroundImage:url!=null&&url.isNotEmpty?NetworkImage(url):null,child:url==null||url.isEmpty?const Icon(Icons.person):null),title:Text((p['display_name']??'Member').toString()),subtitle:Text('ID: ${p['user_code']??''}'));}));
}
