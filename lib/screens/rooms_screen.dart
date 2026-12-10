import 'package:flutter/material.dart';

const _roomBg = Color(0xFF0B1020);
const _roomPanel = Color(0xFF151D33);
const _roomPurple = Color(0xFF8872FF);
const _roomMuted = Color(0xFF98A4BE);

class VoiceRoom {
  VoiceRoom({required this.name, required this.topic, required this.owner, this.isMine = false, this.members = 1, this.micCount = 8});
  final String name;
  final String topic;
  final String owner;
  final bool isMine;
  int members;
  int micCount;
}

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key, this.english = false});
  final bool english;
  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  String tr(String ar, String en) => widget.english ? en : ar;
  final List<VoiceRoom> _rooms = [
    VoiceRoom(name: 'سوالف آخر الليل', topic: 'تعالوا نسولف ونتعرف', owner: 'ليان', members: 12),
    VoiceRoom(name: 'عالم الموسيقى', topic: 'أغاني وذكريات حلوة', owner: 'آدم', members: 8),
    VoiceRoom(name: 'أصدقاء ألفريدو', topic: 'أهلاً بكل الأصدقاء', owner: 'نور', members: 21),
  ];

  bool get _hasRoom => _rooms.any((room) => room.isMine);

  Future<void> _createRoom() async {
    if (_hasRoom) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(tr('لديك غرفة حالياً. احذفها أولاً لإنشاء غرفة جديدة.','You already have a room. Delete it before creating another.'))));
      return;
    }
    final name = TextEditingController();
    final topic = TextEditingController();
    int selectedMics = 8;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _roomPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (context) => StatefulBuilder(builder: (context, setSheetState) => Padding(
        padding: EdgeInsets.fromLTRB(20, 22, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('إنشاء غرفة صوتية','Create voice room'), style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(tr('غرفة خاصة بمجتمعك. يمكنك حذفها وإنشاء غرفة أخرى في أي وقت.','Your own room. Delete it and create another whenever you like.'), style: TextStyle(color: _roomMuted, fontSize: 13)),
          const SizedBox(height: 20),
          TextField(controller: name, maxLength: 30, decoration: const InputDecoration(labelText: tr('اسم الغرفة','Room name'), prefixIcon: Icon(Icons.meeting_room_rounded))),
          const SizedBox(height: 10),
          TextField(controller: topic, maxLength: 80, decoration: const InputDecoration(labelText: tr('وصف مختصر','Short description'), prefixIcon: Icon(Icons.edit_note_rounded))),
          const SizedBox(height: 12),
          Text(tr('عدد المايكات: ','Microphone seats: ') + selectedMics.toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
          Slider(value: selectedMics.toDouble(), min: 1, max: 30, divisions: 29, activeColor: const Color(0xFFE7C77A), label: selectedMics.toString(), onChanged: (v) => setSheetState(() => selectedMics = v.round())),
          const SizedBox(height: 10),
          FilledButton(onPressed: () {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(context, true);
          }, child: const Text(tr('إنشاء الغرفة','Create room'))),
        ]),
      )),
    );
    if (result == true && name.text.trim().isNotEmpty && mounted) {
      setState(() => _rooms.insert(0, VoiceRoom(name: name.text.trim(), topic: topic.text.trim().isEmpty ? tr('غرفتي الصوتية','My voice room') : topic.text.trim(), owner: 'أنت', isMine: true, micCount: selectedMics)));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(tr('تم إنشاء الغرفة التجريبية بنجاح.','Demo room created successfully.'))));
    }
    name.dispose();
    topic.dispose();
  }

  Future<void> _deleteRoom(VoiceRoom room) async {
    final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      backgroundColor: _roomPanel,
      title: Text(tr('حذف الغرفة؟','Delete room?')),
      content: Text(tr('سيتم حذف غرفتك الحالية، وبعدها يمكنك إنشاء غرفة جديدة. سيبقى حسابك ومعرّفك كما هما.','Your current room will be deleted. You can then create another one. Your account and ID will remain unchanged.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('إلغاء','Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('حذف','Delete'))),
      ],
    ));
    if (confirm == true && mounted) setState(() => _rooms.remove(room));
  }

  void _enterRoom(VoiceRoom room) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => VoiceRoomScreen(room: room, english: widget.english, onDelete: room.isMine ? () => _deleteRoom(room) : null)));
  }

  @override
  Widget build(BuildContext context) {
    final mine = _rooms.where((r) => r.isMine).toList();
    final publicRooms = _rooms.where((r) => !r.isMine).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _roomBg,
        appBar: AppBar(backgroundColor: _roomBg, title: const Text('الغرف الصوتية'), centerTitle: false),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _createRoom,
          backgroundColor: _roomPurple,
          icon: const Icon(Icons.add_rounded),
          label: Text(_hasRoom ? 'إدارة غرفتي' : 'إنشاء غرفة'),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 100), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: const LinearGradient(colors: [Color(0xFF40347E), Color(0xFF192B49)])),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مساحتك الصوتية 🎙️', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              SizedBox(height: 7),
              Text('ادخل غرفة، تعرّف على ناس جدد، أو أنشئ غرفتك الخاصة.', style: TextStyle(color: Color(0xFFD4D0F5), height: 1.5)),
            ]),
          ),
          const SizedBox(height: 24),
          if (mine.isNotEmpty) ...[
            const _SectionHeading('غرفتي'),
            ...mine.map((room) => _RoomTile(room: room, onTap: () => _enterRoom(room), onDelete: () => _deleteRoom(room))),
            const SizedBox(height: 18),
          ],
          const _SectionHeading('غرف تگدر تنضم إلها'),
          ...publicRooms.map((room) => _RoomTile(room: room, onTap: () => _enterRoom(room))),
          const SizedBox(height: 20),
          const Text('ملاحظة: الغرف والأعضاء هنا بيانات تجريبية مؤقتة، وليست متصلة بقاعدة البيانات بعد.', style: TextStyle(color: _roomMuted, fontSize: 11, height: 1.5)),
        ]),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
  );
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, required this.onTap, this.onDelete});
  final VoiceRoom room;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 11),
    decoration: BoxDecoration(color: _roomPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF293653))),
    child: ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: Container(width: 48, height: 48, decoration: BoxDecoration(color: _roomPurple.withOpacity(.18), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.graphic_eq_rounded, color: Color(0xFFB9ACFF))),
      title: Text(room.name, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text('${room.topic}\n${room.owner}  •  ${room.members} متصل', maxLines: 2, style: const TextStyle(color: _roomMuted, height: 1.5, fontSize: 12)),
      isThreeLine: true,
      trailing: onDelete == null ? const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: _roomMuted) : PopupMenuButton<String>(
        onSelected: (value) { if (value == 'delete') onDelete?.call(); },
        itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('حذف الغرفة'))],
      ),
    ),
  );
}

class VoiceRoomScreen extends StatefulWidget {
  const VoiceRoomScreen({super.key, required this.room, this.onDelete, this.english = false});
  final VoiceRoom room;
  final bool english;
  final VoidCallback? onDelete;
  @override
  State<VoiceRoomScreen> createState() => _VoiceRoomScreenState();
}

class _VoiceRoomScreenState extends State<VoiceRoomScreen> {
  String tr(String ar, String en) => widget.english ? en : ar;
  bool _micOn = false;
  Future<void> _roomSettings() async {
    int count = widget.room.micCount;
    await showModalBottomSheet(context: context, backgroundColor: _roomPanel, builder: (context) => StatefulBuilder(builder: (context, setSheetState) => Padding(padding: const EdgeInsets.all(22), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(tr('إعدادات الغرفة','Room settings'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 16),
      Text(tr('عدد المايكات: ','Microphone seats: ') + count.toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
      Slider(value: count.toDouble(), min: 1, max: 30, divisions: 29, activeColor: const Color(0xFFE7C77A), onChanged: (v) => setSheetState(() => count = v.round())),
      FilledButton(onPressed: () { setState(() => widget.room.micCount = count); Navigator.pop(context); }, child: Text(tr('حفظ التغييرات','Save changes'))),
    ]))));
  }
  bool _onSeat = false;
  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    return Directionality(
      textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _roomBg,
        appBar: AppBar(backgroundColor: _roomBg, title: Text(room.name), actions: [
          if (room.isMine) IconButton(tooltip: tr('إعدادات الغرفة','Room settings'), onPressed: () => _roomSettings(), icon: const Icon(Icons.settings_rounded)),
        ]),
        body: Column(children: [
          Container(
            margin: const EdgeInsets.all(18), padding: const EdgeInsets.all(20), width: double.infinity,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: const LinearGradient(colors: [Color(0xFF40347E), Color(0xFF192B49)])),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Icon(Icons.circle, color: Color(0xFF39D98A), size: 9), const SizedBox(width: 7), Text(tr('غرفة مباشرة','Live room'), style: const TextStyle(color: Color(0xFFD4D0F5), fontSize: 12)), const Spacer(), Text('${room.members} متصل', style: const TextStyle(color: Colors.white70, fontSize: 12))]),
              const SizedBox(height: 15),
              Text(room.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(room.topic, style: const TextStyle(color: Color(0xFFD4D0F5))),
              const SizedBox(height: 12),
              Text(tr('المنظّم: ','Host: ') + room.owner, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Align(alignment: Alignment.centerRight, child: Text('مقاعد المايك', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)))),
          Expanded(child: GridView.builder(
            padding: const EdgeInsets.all(18), itemCount: room.micCount, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 12, mainAxisSpacing: 18, childAspectRatio: .78),
            itemBuilder: (context, index) {
              final mine = index == 0 && _onSeat;
              return InkWell(
                onTap: () => setState(() => _onSeat = !_onSeat),
                borderRadius: BorderRadius.circular(18),
                child: Column(children: [
                  Container(width: 58, height: 58, decoration: BoxDecoration(color: mine ? _roomPurple.withOpacity(.28) : _roomPanel, borderRadius: BorderRadius.circular(19), border: Border.all(color: mine ? _roomPurple : const Color(0xFF293653))), child: Icon(mine ? Icons.person_rounded : Icons.add_rounded, color: mine ? Colors.white : _roomMuted, size: 27)),
                  const SizedBox(height: 7),
                  Text(mine ? tr('أنت','You') : tr('مقعد ','Seat ') + '${index + 1}', style: const TextStyle(color: _roomMuted, fontSize: 10)),
                ]),
              );
            },
          )),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            decoration: const BoxDecoration(color: Color(0xFF11182A), border: Border(top: BorderSide(color: Color(0xFF252F49)))),
            child: Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => setState(() => _micOn = !_micOn), icon: Icon(_micOn ? Icons.mic_rounded : Icons.mic_off_rounded), label: Text(_micOn ? tr('إغلاق المايك','Mute microphone') : tr('تشغيل المايك','Turn on microphone')), style: FilledButton.styleFrom(backgroundColor: _micOn ? const Color(0xFF269B72) : _roomPurple))),
              const SizedBox(width: 10),
              IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.call_end_rounded), tooltip: tr('مغادرة الغرفة','Leave room')),
            ]),
          ),
          if (widget.onDelete != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: TextButton.icon(onPressed: widget.onDelete, icon: const Icon(Icons.delete_outline_rounded), label: Text(tr('حذف غرفتي','Delete my room')))),
        ]),
      ),
    );
  }
}
