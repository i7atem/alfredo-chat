import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'rooms_screen.dart';

const _bg = Color(0xFF0B1020);
const _panel = Color(0xFF151D33);
const _purple = Color(0xFF8872FF);
const _muted = Color(0xFF98A4BE);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  static const _people = [
    ['ليان', 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=240'],
    ['آدم', 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=240'],
    ['نور', 'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?w=240'],
    ['سيف', 'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=240'],
    ['جوري', 'https://images.unsplash.com/photo-1531123897727-8f129e1688ce?w=240'],
  ];

  static const _rooms = [
    ['سوالف آخر الليل', '12 متصل', 'https://images.unsplash.com/photo-1516280440614-37939bbacd81?w=900'],
    ['عالم الموسيقى', '8 متصلين', 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?w=900'],
    ['أصدقاء ألفريدو', '21 متصل', 'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?w=900'],
  ];

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final label = user?.phone ?? user?.email ?? 'عضو جديد';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: IndexedStack(
            index: _tab,
            children: [
              _home(label),
              _simplePage(Icons.people_alt_rounded, 'الأصدقاء', 'قريباً تگدر تكتشف أصدقاء جدد وتضيفهم.'),
              _simplePage(Icons.person_rounded, 'ملفي الشخصي', 'هنا راح يظهر ملفك وصورتك ومعرّفك.'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(\n          onPressed: _openRooms,\n          backgroundColor: _purple,\n          icon: const Icon(Icons.mic_rounded),\n          label: const Text('الغرف الصوتية'),\n        ),\n        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: Color(0xFF11182A),
            border: Border(top: BorderSide(color: Color(0xFF252F49))),
          ),
          child: NavigationBar(
            backgroundColor: const Color(0xFF11182A),
            indicatorColor: _purple.withOpacity(.20),
            selectedIndex: _tab,
            onDestinationSelected: (value) => setState(() => _tab = value),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
              NavigationDestination(icon: Icon(Icons.people_alt_outlined), label: 'الأصدقاء'),
              NavigationDestination(icon: Icon(Icons.person_outline_rounded), label: 'حسابي'),
            ],
          ),
        ),
      ),
    );
  }

  void _openRooms() {\n    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoomsScreen()));\n  }\n\n  Widget _home(String label) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Row(
              children: [
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(colors: [Color(0xFFA997FF), Color(0xFF6049D8)]),
                  ),
                  child: const Icon(Icons.forum_rounded, color: Colors.white, size: 27),
                ),
                const SizedBox(width: 12),
                const Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ALFREDO', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.8)),
                    SizedBox(height: 2),
                    Text('مكانك بين الأصدقاء', style: TextStyle(color: _muted, fontSize: 12)),
                  ],
                )),
                _roundAction(Icons.search_rounded, () {}),
                const SizedBox(width: 9),
                _roundAction(Icons.notifications_none_rounded, () {}),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(child: _welcomeCard(label)),
        SliverToBoxAdapter(child: _sectionTitle('المتصلون الآن', 'عرض الكل')),
        SliverToBoxAdapter(child: SizedBox(
          height: 104,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            scrollDirection: Axis.horizontal,
            itemCount: _people.length,
            separatorBuilder: (_, __) => const SizedBox(width: 17),
            itemBuilder: (context, index) {
              final person = _people[index];
              return Column(children: [
                Stack(children: [
                  _avatar(person[1], 62),
                  Positioned(left: 1, bottom: 2, child: Container(
                    width: 13, height: 13,
                    decoration: BoxDecoration(color: const Color(0xFF39D98A), shape: BoxShape.circle, border: Border.all(color: _bg, width: 2)),
                  )),
                ]),
                const SizedBox(height: 7),
                Text(person[0], style: const TextStyle(fontSize: 12, color: Color(0xFFDCE2F1))),
              ]);
            },
          ),
        )),
        SliverToBoxAdapter(child: _sectionTitle('غرف صوتية مميزة', 'كل الغرف')),
        SliverToBoxAdapter(child: SizedBox(
          height: 190,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            scrollDirection: Axis.horizontal,
            itemCount: _rooms.length,
            separatorBuilder: (_, __) => const SizedBox(width: 13),
            itemBuilder: (context, index) => _roomCard(_rooms[index]),
          ),
        )),
        SliverToBoxAdapter(child: _sectionTitle('اكتشف ألفريدو', '')),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          child: Row(children: [
            Expanded(child: _feature(Icons.chat_bubble_rounded, 'دردشات', 'احچي ويا أصدقائك', const Color(0xFF7664E8))),
            const SizedBox(width: 12),
            Expanded(child: _feature(Icons.card_giftcard_rounded, 'الهدايا', 'شارك لحظات حلوة', const Color(0xFFE17AB5))),
          ]),
        )),
      ],
    );
  }

  Widget _welcomeCard(String label) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 16, 18, 20),
      padding: const EdgeInsets.all(20),
      height: 158,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(0xFF40347E), Color(0xFF242B58), Color(0xFF17243E)],
        ),
        boxShadow: [BoxShadow(color: _purple.withOpacity(.14), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Stack(children: [
        Positioned(left: -10, top: -26, child: Icon(Icons.blur_on_rounded, size: 150, color: Colors.white.withOpacity(.05))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('هلا بيك بعالم ألفريدو ✨', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: Color(0xFFD3CCFF), fontSize: 12)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withOpacity(.13), borderRadius: BorderRadius.circular(12)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.explore_rounded, size: 16),
              SizedBox(width: 7),
              Text('اكتشف مجتمعك', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
      ]),
    );
  }

  Widget _sectionTitle(String title, String action) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(children: [
        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (action.isNotEmpty) Text(action, style: const TextStyle(color: Color(0xFFB2A5FF), fontSize: 12)),
      ]),
    );
  }

  Widget _roomCard(List<String> room) {
    return Container(
      width: 245,
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF293653))),
      clipBehavior: Clip.antiAlias,
      child: Stack(fit: StackFit.expand, children: [
        Image.network(room[2], fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFF293653), child: const Icon(Icons.graphic_eq_rounded, size: 52, color: _muted))),
        DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withOpacity(.05), Colors.black.withOpacity(.82)]))),
        Positioned(right: 13, top: 12, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(color: const Color(0xFFE54D75), borderRadius: BorderRadius.circular(20)),
          child: const Row(children: [Icon(Icons.mic_rounded, size: 12), SizedBox(width: 4), Text('مباشر', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))]),
        )),
        Positioned(right: 14, left: 12, bottom: 13, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(room[0], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Row(children: [const Icon(Icons.headphones_rounded, size: 14, color: Color(0xFFD5CFFF)), const SizedBox(width: 5), Text(room[1], style: const TextStyle(fontSize: 11, color: Color(0xFFE0E4F0)))]),
        ])),
      ]),
    );
  }

  Widget _feature(IconData icon, String title, String subtitle, Color color) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF293653))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: color.withOpacity(.18), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color)),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: _muted, fontSize: 11)),
      ]),
    );
  }

  Widget _avatar(String url, double size) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size),
      child: Image.network(url, width: size, height: size, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(width: size, height: size, color: const Color(0xFF303A59), child: const Icon(Icons.person_rounded, color: Colors.white70))),
    );
  }

  Widget _roundAction(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(width: 42, height: 42, decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF293653))), child: Icon(icon, size: 21, color: const Color(0xFFDDE3F3))),
    );
  }

  Widget _simplePage(IconData icon, String title, String subtitle) {
    return Center(child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 88, height: 88, decoration: BoxDecoration(color: _purple.withOpacity(.16), borderRadius: BorderRadius.circular(28)), child: Icon(icon, color: const Color(0xFFB9ACFF), size: 42)),
        const SizedBox(height: 20),
        Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
        const SizedBox(height: 9),
        Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: _muted, height: 1.6)),
      ]),
    ));
  }
}
