import 'package:flutter/material.dart';
import '../services/app_data_service.dart';
class MessageRequestsScreen extends StatefulWidget{
 const MessageRequestsScreen({super.key,required this.english});
 final bool english;
 @override State<MessageRequestsScreen> createState()=>_MessageRequestsScreenState();
}
class _MessageRequestsScreenState extends State<MessageRequestsScreen>{
 List<Map<String,dynamic>> rows=[];bool loading=true;
 String tr(String a,String b)=>widget.english?b:a;
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{final r=await AppDataService.instance.fetchIncomingMessageRequests();if(mounted)setState(()=>rows=r);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>loading=false);}}
 Future<void> respond(Map<String,dynamic> r,bool accept)async{try{await AppDataService.instance.respondMessageRequest(r['id'].toString(),accept:accept);if(!mounted)return;ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(accept?tr('تم قبول الطلب، المحادثة متاحة الآن.','Request accepted. Chat is now available.'):tr('تم رفض الطلب.','Request declined.'))));if(accept)Navigator.pop(context,true);else await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
 @override Widget build(BuildContext context)=>Directionality(textDirection:widget.english?TextDirection.ltr:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(tr('طلبات المراسلة','Message requests')),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):rows.isEmpty?Center(child:Text(tr('ما عندك طلبات مراسلة حالياً.','No message requests right now.'))):ListView.separated(padding:const EdgeInsets.all(14),itemCount:rows.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(context,i){final r=rows[i];final p=r['sender'] as Map<String,dynamic>?;return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[CircleAvatar(backgroundImage:p?['avatar_url']!=null?NetworkImage(p!['avatar_url']):null,child:p?['avatar_url']==null?const Icon(Icons.person):null),const SizedBox(width:10),Expanded(child:Text((p?['display_name']??'Member').toString(),style:const TextStyle(fontWeight:FontWeight.bold))),Text('ID ${p?['user_code']??''}',style:const TextStyle(fontSize:11))]),if((r['message']??'').toString().isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Text(r['message'].toString())),Row(children:[Expanded(child:OutlinedButton(onPressed:()=>respond(r,false),child:Text(tr('رفض','Decline')))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:()=>respond(r,true),child:Text(tr('قبول وفتح الخاص','Accept & chat'))))])]))); })));
}
