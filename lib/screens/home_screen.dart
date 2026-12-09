import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final label = user?.phone ?? user?.email ?? 'مستخدم ألفريدو';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'ALFREDO CHAT',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2),
          ),
          actions: [
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: () async {
                await Supabase.instance.client.auth.signOut();
                if (context.mounted) Navigator.of(context).pop();
              },
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.all(18),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF30275E), Color(0xFF1B2948)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.waving_hand_rounded, color: Color(0xFFC0B4FF), size: 30),
                    const SizedBox(height: 12),
                    const Text('هلا بيك بألفريدو!', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text(label, style: const TextStyle(color: Color(0xFFD1CBEF))),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                child: Row(
                  children: [
                    Text('المحادثات', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                    Spacer(),
                    Text('قريباً', style: TextStyle(color: Color(0xFFA895FF), fontSize: 12)),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.chat_bubble_outline_rounded, size: 58, color: Color(0xFF64708A)),
                      SizedBox(height: 14),
                      Text('ماكو محادثات حالياً', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      SizedBox(height: 7),
                      Text(
                        'قائمة الأصدقاء والرسائل راح تظهر هنا.',
                        style: TextStyle(color: Color(0xFF8792AA)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: 0,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'الدردشات'),
            NavigationDestination(icon: Icon(Icons.people_outline), label: 'الأصدقاء'),
            NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
          ],
        ),
      ),
    );
  }
}
