import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supaUrl = String.fromEnvironment('SUPABASE_URL');
const supaKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
late SupabaseClient db;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (supaUrl.isEmpty || supaKey.isEmpty) {
    runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('Konfigurasi DIRECT belum tersedia.')))));
    return;
  }
  await Supabase.initialize(url: supaUrl, publishableKey: supaKey);
  db = Supabase.instance.client;
  runApp(const DirectApp());
}

class DirectApp extends StatelessWidget {
  const DirectApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'DIRECT', debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: const Color(0xff0c1019),
      colorScheme: const ColorScheme.dark(primary: Color(0xff9182ff)),
      inputDecorationTheme: const InputDecorationTheme(filled: true, fillColor: Color(0xff171d2a)),
    ), home: const AuthGate());
}
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: db.auth.onAuthStateChange,
    builder: (context,s) => db.auth.currentSession == null ? const LoginPage() : const HomePage());
}
class LoginPage extends StatefulWidget { const LoginPage({super.key}); @override State<LoginPage> createState()=>_LoginPageState(); }
class _LoginPageState extends State<LoginPage> {
  final email=TextEditingController(), pass=TextEditingController(), name=TextEditingController();
  bool signup=false,busy=false; String notice='';
  Future<void> act() async {
    setState(()=>busy=true);
    try {
      if(signup){
        if(name.text.trim().isEmpty) throw Exception('Nama belum diisi.');
        if(pass.text.length<8) throw Exception('Kata sandi minimal 8 karakter.');
        final base=name.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'),'');
        final suffix=DateTime.now().millisecondsSinceEpoch.toString().substring(7);
        final uname=(base.isEmpty?'direct':base.substring(0,base.length.clamp(1,14)))+'_'+suffix;
        await db.auth.signUp(email:email.text.trim(),password:pass.text,data:{'display_name':name.text.trim(),'username':uname});
        notice='Pendaftaran diproses. Periksa email untuk verifikasi jika diminta.';
      } else { await db.auth.signInWithPassword(email:email.text.trim(),password:pass.text); notice='Berhasil masuk.'; }
    } catch(e){ notice=e.toString(); }
    finally { if(mounted)setState(()=>busy=false); }
  }
  @override void dispose(){email.dispose();pass.dispose();name.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:440),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const Icon(Icons.forum_rounded,size:62,color:Color(0xff9182ff)),const SizedBox(height:12),
    const Text('DIRECT',textAlign:TextAlign.center,style:TextStyle(fontSize:34,fontWeight:FontWeight.w900,letterSpacing:3)),
    const Text('Percakapanmu. Ruangmu.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:30),
    if(signup)...[TextField(controller:name,decoration:const InputDecoration(labelText:'Nama tampilan')),const SizedBox(height:12)],
    TextField(controller:email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'Email')),const SizedBox(height:12),
    TextField(controller:pass,obscureText:true,decoration:const InputDecoration(labelText:'Kata sandi (min. 8 karakter)')),const SizedBox(height:16),
    FilledButton(onPressed:busy?null:act,child:busy?const CircularProgressIndicator():Text(signup?'Buat akun':'Masuk')),
    TextButton(onPressed:()=>setState(()=>signup=!signup),child:Text(signup?'Sudah punya akun? Masuk':'Belum punya akun? Daftar')),
    if(!signup)TextButton(onPressed:busy?null:()async{try{await db.auth.resetPasswordForEmail(email.text.trim());setState(()=>notice='Tautan reset dikirim jika email terdaftar.');}catch(e){setState(()=>notice=e.toString());}},child:const Text('Lupa kata sandi?')),
    if(notice.isNotEmpty)Text(notice,textAlign:TextAlign.center,style:const TextStyle(color:Color(0xffb6acff))),
  ]))))));
}

class HomePage extends StatefulWidget { const HomePage({super.key}); @override State<HomePage> createState()=>_HomePageState(); }
class _HomePageState extends State<HomePage>{
  int tab=0;
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('DIRECT'),actions:[IconButton(onPressed:()=>db.auth.signOut(),icon:const Icon(Icons.logout))]),
    body:tab==0?const ConversationList():ProfilePage(onSaved:()=>setState((){})),
    floatingActionButton:tab==0?FloatingActionButton(onPressed:()=>newChat(context),child:const Icon(Icons.add_comment_outlined)):null,
    bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[
      NavigationDestination(icon:Icon(Icons.chat_bubble_outline),label:'Chat'),
      NavigationDestination(icon:Icon(Icons.person_outline),label:'Profil')]),
  );
  Future<void> newChat(BuildContext context) async {
    final c=TextEditingController();
    final value=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:const Text('Chat baru'),content:TextField(controller:c,decoration:const InputDecoration(hintText:'@username')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Batal')),FilledButton(onPressed:()=>Navigator.pop(d,c.text),child:const Text('Cari'))]));
    c.dispose(); if(value==null||value.trim().isEmpty)return;
    try{
      final p=await db.from('profiles').select('id,display_name').eq('username',value.trim().replaceFirst('@','').toLowerCase()).maybeSingle();
      if(p==null)throw Exception('Username tidak ditemukan.');
      final me=db.auth.currentUser!.id, other=p['id'].toString();
      if(me==other)throw Exception('Tidak bisa chat dengan diri sendiri.');
      final memberships=await db.from('conversation_members').select('conversation_id').eq('user_id',me);
      final ids=memberships.map<String>((x)=>x['conversation_id'].toString()).toList();
      String? cid;
      if(ids.isNotEmpty){
        final rows=await db.from('conversations').select('id').eq('kind','direct').inFilter('id',ids);
        for(final row in rows){final ms=await db.from('conversation_members').select('user_id').eq('conversation_id',row['id'].toString());if(ms.any((m)=>m['user_id']==other)){cid=row['id'].toString();break;}}
      }
      if(cid==null){
        final made=await db.from('conversations').insert({'kind':'direct','created_by':me,'last_message':'Mulai percakapan'}).select('id').single();
        cid=made['id'].toString();
        await db.from('conversation_members').insert([{'conversation_id':cid,'user_id':me,'role':'owner'},{'conversation_id':cid,'user_id':other,'role':'member'}]);
      }
      if(context.mounted)Navigator.push(context,MaterialPageRoute(builder:(_)=>ChatPage(id:cid!,title:p['display_name']?.toString()??value)));
    }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
}
class ConversationList extends StatelessWidget {
  const ConversationList({super.key});
  Stream<List<Map<String,dynamic>>> get stream=>db.from('conversation_members').stream(primaryKey:['conversation_id','user_id']).eq('user_id',db.auth.currentUser!.id).asyncMap((ms)async{
    if(ms.isEmpty)return <Map<String,dynamic>>[];
    final ids=ms.map((m)=>m['conversation_id'].toString()).toList();
    final rows=await db.from('conversations').select().inFilter('id',ids).order('updated_at',ascending:false);
    return List<Map<String,dynamic>>.from(rows);
  });
  @override Widget build(BuildContext context)=>StreamBuilder<List<Map<String,dynamic>>>(stream:stream,builder:(context,s){
    if(s.hasError)return Center(child:Text('Gagal memuat chat: '+s.error.toString()));
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    if(s.data!.isEmpty)return const Center(child:Text('Belum ada chat. Tekan + untuk memulai.'));
    return ListView.separated(itemCount:s.data!.length,separatorBuilder:(_,__)=>const Divider(color:Colors.white10),itemBuilder:(context,i){
      final row=s.data![i];
      return FutureBuilder<List<Map<String,dynamic>>>(future:db.from('conversation_members').select('user_id').eq('conversation_id',row['id'].toString()),builder:(context,m){
        final others=(m.data??[]).map((x)=>x['user_id'].toString()).where((x)=>x!=db.auth.currentUser!.id).toList();
        return FutureBuilder<Map<String,dynamic>?>(future:others.isEmpty?Future.value(null):db.from('profiles').select('display_name').eq('id',others.first).maybeSingle(),builder:(context,p){
          final title=row['title']?.toString().isNotEmpty==true?row['title'].toString():(p.data?['display_name']?.toString()??'Percakapan');
          return ListTile(leading:CircleAvatar(child:Text(title.isEmpty?'D':title[0].toUpperCase())),title:Text(title),subtitle:Text(row['last_message']?.toString()??'Mulai percakapan',maxLines:1,overflow:TextOverflow.ellipsis),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ChatPage(id:row['id'].toString(),title:title))));
        });
      });
    });
  });
}
class ChatPage extends StatefulWidget { const ChatPage({super.key,required this.id,required this.title}); final String id,title; @override State<ChatPage> createState()=>_ChatPageState(); }
class _ChatPageState extends State<ChatPage>{
  final input=TextEditingController(); bool busy=false;
  Stream<List<Map<String,dynamic>>> get messages=>db.from('messages').stream(primaryKey:['id']).eq('conversation_id',widget.id).order('created_at');
  Future<void> send()async{final body=input.text.trim();if(body.isEmpty||busy)return;setState(()=>busy=true);try{await db.from('messages').insert({'conversation_id':widget.id,'sender_id':db.auth.currentUser!.id,'body':body,'message_type':'text'});input.clear();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>busy=false);}}
  @override void dispose(){input.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.title)),body:Column(children:[
    Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(stream:messages,builder:(context,s){
      if(s.hasError)return Center(child:Text('Pesan gagal dimuat: '+s.error.toString()));
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      if(s.data!.isEmpty)return const Center(child:Text('Kirim pesan pertama.'));
      return ListView.builder(padding:const EdgeInsets.all(14),itemCount:s.data!.length,itemBuilder:(context,i){
        final row=s.data![i],mine=row['sender_id']==db.auth.currentUser!.id;
        return Align(alignment:mine?Alignment.centerRight:Alignment.centerLeft,child:Container(margin:const EdgeInsets.only(bottom:8),padding:const EdgeInsets.all(12),constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.8),decoration:BoxDecoration(color:mine?const Color(0xff5146a3):const Color(0xff1a2030),borderRadius:BorderRadius.circular(16)),child:Text(row['body']?.toString()??'')));
      });
    })),
    SafeArea(child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[Expanded(child:TextField(controller:input,minLines:1,maxLines:4,decoration:const InputDecoration(hintText:'Tulis pesan...'))),const SizedBox(width:8),IconButton.filled(onPressed:busy?null:send,icon:const Icon(Icons.send))])))
  ]));
}
class ProfilePage extends StatefulWidget { const ProfilePage({super.key,required this.onSaved}); final VoidCallback onSaved; @override State<ProfilePage> createState()=>_ProfilePageState(); }
class _ProfilePageState extends State<ProfilePage>{
  final name=TextEditingController(),username=TextEditingController(),about=TextEditingController();bool loaded=false,busy=false;
  @override void dispose(){name.dispose();username.dispose();about.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>FutureBuilder<Map<String,dynamic>?>(future:db.from('profiles').select().eq('id',db.auth.currentUser!.id).maybeSingle(),builder:(context,s){
    if(s.hasData&&!loaded){final p=s.data!;name.text=p['display_name']?.toString()??'';username.text=p['username']?.toString()??'';about.text=p['about']?.toString()??'';loaded=true;}
    return ListView(padding:const EdgeInsets.all(18),children:[
      Text(db.auth.currentUser?.email??'Akun DIRECT',style:const TextStyle(color:Colors.white60)),const SizedBox(height:18),
      TextField(controller:name,decoration:const InputDecoration(labelText:'Nama tampilan')),const SizedBox(height:12),
      TextField(controller:username,decoration:const InputDecoration(labelText:'Username')),const SizedBox(height:12),
      TextField(controller:about,maxLines:3,decoration:const InputDecoration(labelText:'Bio')),const SizedBox(height:16),
      FilledButton(onPressed:busy?null:()async{setState(()=>busy=true);try{final u=username.text.trim().replaceFirst('@','').toLowerCase();if(!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(u))throw Exception('Username 3-24 karakter: huruf kecil, angka, garis bawah.');await db.from('profiles').update({'display_name':name.text.trim(),'username':u,'about':about.text.trim(),'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',db.auth.currentUser!.id);if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profil disimpan.')));widget.onSaved();}catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}finally{if(mounted)setState(()=>busy=false);}},child:busy?const CircularProgressIndicator():const Text('Simpan profil')),
      const SizedBox(height:16),OutlinedButton(onPressed:()=>db.auth.signOut(),child:const Text('Keluar'))
    ]);
  });
}
