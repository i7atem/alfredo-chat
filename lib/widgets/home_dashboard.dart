import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:country_picker/country_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/home_visual_tokens.dart';
import '../services/app_data_service.dart';
import '../screens/create_post_screen.dart';
import 'royal_avatar_frame.dart';

// Main social dashboard, kept independent from account and voice services.
class HomeDashboard extends StatefulWidget {
  const HomeDashboard({
    super.key,
    required this.english,
    required this.account,
    required this.profile,
    required this.progress,
    required this.rooms,
    required this.recentRooms,
    required this.people,
    required this.loading,
    required this.onOpenRooms,
    required this.onGames,
    required this.onOpenRoom,
    required this.onSearch,
    required this.onMessages,
    required this.onMember,
    required this.onNotifications,
    required this.onLanguage,
    required this.onVip,
    required this.onStore,
    required this.onRefresh,
    required this.onCommunity,
    required this.onProfile,
  });

  final bool english;
  final String account;
  final Map<String, dynamic> profile, progress;
  final List<Map<String, dynamic>> rooms, recentRooms, people;
  final bool loading;
  final VoidCallback onOpenRooms, onGames, onProfile;
  final Future<void> Function(Map<String, dynamic>) onOpenRoom;
  final VoidCallback onSearch, onMessages, onNotifications, onLanguage, onVip, onStore, onCommunity;
  final Future<void> Function(Map<String, dynamic>) onMember;
  final Future<void> Function() onRefresh;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> with SingleTickerProviderStateMixin {
  bool demoMode = false;
  int selectedHomeTab = 0;
  String selectedRoomSort = 'popular';
  late final AnimationController _tickerController;
  String selectedCountryCode = 'ALL';
  String selectedCountryName = 'كل الدول';
  String selectedCountryFlag = '🌍';
  bool _partyLoading = false;
  int _agencyAdFetchAttempts = 0;
  static bool _agencyAdPopupShownThisLaunch = false;
  List<Map<String, dynamic>> _partyPosts = [], _partyBanners = [], _partyAds = [];
  String tr(String ar, String en) => widget.english ? en : ar;

  @override
  void initState() {
    super.initState();
    _tickerController = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
    _loadPartyFeed();
  }

  @override
  void dispose() {
    _tickerController.dispose();
    super.dispose();
  }

  Future<void> _loadPartyFeed() async {
    if (mounted) setState(() => _partyLoading = true);
    try {
      final results = await Future.wait<List<Map<String, dynamic>>>([
        AppDataService.instance.fetchCommunityBanners(),
        AppDataService.instance.fetchPosts(),
      ]);
      if (!mounted) return;
      setState(() {
        _partyBanners = results[0];
        _partyPosts = results[1];
      });
    } catch (e) {
      debugPrint('Alfredo party feed load failed: $e');
    } finally {
      if (mounted) setState(() => _partyLoading = false);
    }
    await _loadAgencyAdsForLaunchPopup();
  }

  Future<void> _loadAgencyAdsForLaunchPopup() async {
    try {
      final rows = await Supabase.instance.client
          .from('agency_ads')
          .select('id,advertiser_id,body,is_pinned,created_at,expires_at,agencies(name,avatar_url)')
          .eq('status', 'published')
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('is_pinned', ascending: false)
          .order('created_at', ascending: false)
          .limit(12);
      final ads = List<Map<String, dynamic>>.from(rows);
      final ids = ads.map((ad) => ad['advertiser_id'].toString()).toSet().toList();
      if (ids.isNotEmpty) {
        final people = await Supabase.instance.client
            .from('member_directory')
            .select('user_id,user_code,display_name,avatar_url,bio,is_private')
            .inFilter('user_id', ids);
        final byId = {for (final person in people) person['user_id'].toString(): person};
        for (final ad in ads) {
          ad['advertiser'] = byId[ad['advertiser_id'].toString()];
        }
      }
      if (!mounted) return;
      setState(() {
        _partyAds = ads.where((ad) => ad['advertiser'] != null).toList();
      });
      _agencyAdFetchAttempts = 0;
      // A successful empty response also completes this launch's popup check.
      if (_agencyAdPopupShownThisLaunch) return;
      _agencyAdPopupShownThisLaunch = true;
      if (_partyAds.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showAgencyAdDetails(_partyAds.first);
        });
      }
    } catch (e) {
      debugPrint('Alfredo agency ad fetch failed: $e');
      if (!mounted || _agencyAdPopupShownThisLaunch || _agencyAdFetchAttempts >= 2) return;
      _agencyAdFetchAttempts++;
      await Future.delayed(const Duration(seconds: 6));
      if (mounted && !_agencyAdPopupShownThisLaunch) {
        await _loadAgencyAdsForLaunchPopup();
      }
    }
  }

  Future<void> _showAgencyAdDetails(Map<String, dynamic> ad) async {
    final agency = ad['agencies'] is Map
        ? Map<String, dynamic>.from(ad['agencies'] as Map)
        : <String, dynamic>{};
    final person = ad['advertiser'] is Map
        ? Map<String, dynamic>.from(ad['advertiser'] as Map)
        : <String, dynamic>{};
    final isPrivate = person['is_private'] == true;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF130629),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.campaign_rounded, color: Color(0xFFFFD978), size: 22),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      (agency['name'] ?? tr('إعلان وكالة', 'Agency ad')).toString(),
                      style: const TextStyle(
                        color: Color(0xFFFFD978),
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (ad['is_pinned'] == true)
                    const Icon(Icons.push_pin_rounded, color: Color(0xFFD8B4FE), size: 17),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                (ad['body'] ?? '').toString(),
                style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.55),
              ),
              const Divider(color: Colors.white24, height: 24),
              Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundImage: !isPrivate && (person['avatar_url'] ?? '').toString().isNotEmpty
                        ? NetworkImage(person['avatar_url'].toString())
                        : null,
                    child: isPrivate || (person['avatar_url'] ?? '').toString().isEmpty
                        ? const Icon(Icons.person_rounded, color: Colors.white70)
                        : null,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (person['display_name'] ?? tr('معلن الوكالة', 'Agency advertiser')).toString(),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'ID ' + (person['user_code'] ?? '').toString(),
                          style: const TextStyle(color: Color(0xFFFFD778), fontSize: 11),
                        ),
                        if (isPrivate)
                          Text(
                            tr('هذا الحساب يقيّد عرض تفاصيل الملف الشخصي.', 'This account limits profile details.'),
                            style: const TextStyle(color: Colors.white54, fontSize: 10),
                          )
                        else if ((person['bio'] ?? '').toString().trim().isNotEmpty)
                          Text(
                            person['bio'].toString(),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white60, fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('إغلاق', 'Close')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _covers = [
    'https://images.unsplash.com/photo-1519608487953-e999c86e7455?w=900&q=85',
    'https://images.unsplash.com/photo-1470252649378-9c29740c9fa8?w=900&q=85',
    'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=900&q=85',
    'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?w=900&q=85',
    'https://images.unsplash.com/photo-1448375240586-882707db888b?w=900&q=85',
    'https://images.unsplash.com/photo-1509316785289-025f5b846b35?w=900&q=85',
    'https://images.unsplash.com/photo-1470770841072-f978cf4d019e?w=900&q=85',
    'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?w=900&q=85',
  ];

  List<Map<String, dynamic>> get shownRooms => demoMode ? List.generate(8, (i) => {
    'id': 'preview-room-$i',
    'name': ['سوالف المساء','ليالي بغداد','مزاج رايق','أصدقاء للأبد','قهوة ووناسة','عالم الألعاب','صوت المطر','استراحة الأحبة'][i],
    'description': 'مجتمع يجمعنا بالصوت',
    'category': ['chat','music','social','games','chat','games','music','social'][i],
    'cover_url': _covers[i],
    'member_count': 12 + i * 3,
    'members': List.generate(3, (j) => {'profile': {'display_name': 'عضو ${i * 3 + j + 1}', 'avatar_url': 'https://i.pravatar.cc/100?img=${(i * 3 + j + 1)}'}}),
    'id_seed': i,
  }) : widget.rooms;

  List<Map<String, dynamic>> get shownPeople => demoMode ? List.generate(20, (i) => {
    'user_id': 'preview-user-$i',
    'display_name': ['نور','ليان','سيف','زينب','علي','مريم','آدم','رُبى','حيدر','شهد','يوسف','رنا','كرار','لمى','مصطفى','تالا','حسن','فرح','عمر','دانا'][i],
    'user_code': 'ALF${2300 + i}',
    'avatar_url': 'https://i.pravatar.cc/120?img=${i + 1}',
    'support_level': (i % 8) + 1,
    'is_online': i % 3 != 0,
  }) : widget.people;

  Color get ink => Theme.of(context).brightness == Brightness.dark
      ? HomeVisualTokens.ink : HomeVisualTokens.lightInk;
  Color get muted => Theme.of(context).brightness == Brightness.dark
      ? HomeVisualTokens.muted : HomeVisualTokens.lightMuted;
  bool get light => Theme.of(context).brightness == Brightness.light;

  @override
  Widget build(BuildContext context) {
    final allRooms = shownRooms;
    final popularRooms = List<Map<String, dynamic>>.from(allRooms.where((room) => room['status']?.toString() == 'open'))
      ..sort((a, b) => ((b['interaction_score'] as num?)?.toInt() ?? ((b['member_count'] as num?)?.toInt() ?? 0))
        .compareTo((a['interaction_score'] as num?)?.toInt() ?? ((a['member_count'] as num?)?.toInt() ?? 0)));
    final newRooms = List<Map<String, dynamic>>.from(allRooms.where((room) => room['status']?.toString() == 'open'))
      ..sort((a, b) => (DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0))
        .compareTo(DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0)));
    final recentRooms = List<Map<String, dynamic>>.from(widget.recentRooms)
      ..sort((a, b) => (DateTime.tryParse(b['last_visited_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0))
        .compareTo(DateTime.tryParse(a['last_visited_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0)));
    final visibleRooms = selectedHomeTab == 0
      ? recentRooms.where((r) => selectedCountryCode == 'ALL' || ((r['owner'] as Map?)?['country_iso'] ?? r['country_iso'] ?? '').toString().toUpperCase() == selectedCountryCode).toList()
      : selectedHomeTab == 1
        ? (selectedRoomSort == 'new' ? newRooms : popularRooms).where((r) => selectedCountryCode == 'ALL' || ((r['owner'] as Map?)?['country_iso'] ?? r['country_iso'] ?? '').toString().toUpperCase() == selectedCountryCode).toList()
        : <Map<String, dynamic>>[];
    final people = shownPeople;
    return Stack(
      children: [
        Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: light
              ? [HomeVisualTokens.lightBackground, const Color(0xFFF1EEFF)]
              : [const Color(0xFF2E1065), const Color(0xFF130629), const Color(0xFF090316)],
          ),
        ))),
        if (!light) ...[
          _glow(const Color(0xFF9B55D5).withOpacity(.18), const Alignment(-1.2, -.8), 220),
          _glow(const Color(0xFFFFC52E).withOpacity(.10), const Alignment(1.2, -.1), 210),
          _glow(const Color(0xFF7540B8).withOpacity(.16), const Alignment(.1, 1.1), 240),
        ],
        RefreshIndicator(
          onRefresh: widget.onRefresh,
          color: const Color(0xFF9C20FF),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            children: [
              _topBar(),
              const SizedBox(height: 12),
              _homeTabs(),
              const SizedBox(height: 14),
              if (selectedHomeTab == 2) _partyLanding() else _featuredBanner(),
              if (selectedHomeTab != 2) ...[const SizedBox(height: 10), _tickerBar()],
              const SizedBox(height: 16),
              if (selectedHomeTab != 2) _sectionTitle(tr('اختصارات سريعة','Quick access'), tr('كل ما تحتاجه بلمسة','Your world, one tap away')),
              const SizedBox(height: 12),
              if (selectedHomeTab != 2) Row(
                children: [
                  Expanded(child: _quickTile(
                    icon: Icons.graphic_eq_rounded,
                    title: tr('الغرف','Rooms'),
                    onTap: widget.onOpenRooms,
                  )),
                  const SizedBox(width: 9),
                  Expanded(child: _quickTile(
                    icon: Icons.sports_esports_rounded,
                    title: tr('الألعاب','Games'),
                    onTap: widget.onGames,
                  )),
                  const SizedBox(width: 9),
                  Expanded(child: _quickTile(
                    icon: Icons.groups_rounded,
                    title: tr('المجتمع','Community'),
                    onTap: widget.onCommunity,
                  )),
                  const SizedBox(width: 9),
                  Expanded(child: _quickTile(
                    icon: Icons.shopping_bag_rounded,
                    title: tr('المتجر','Store'),
                    onTap: widget.onStore,
                  )),
                ],
              ),
              if (selectedHomeTab != 2) ...[
                const SizedBox(height: 20),
                _countryStrip(),
                const SizedBox(height: 14),
                _sortChips(),
                const SizedBox(height: 20),
                _sectionTitle(selectedHomeTab == 0 ? tr('رومات دخلتها سابقاً','Recently visited rooms') : tr(selectedRoomSort == 'new' ? 'أحدث الرومات' : 'الرومات الأكثر تفاعلاً', selectedRoomSort == 'new' ? 'Newest rooms' : 'Most active rooms'), selectedHomeTab == 0 ? tr('ارجع للرومات اللي زرتها','Return to rooms you visited') : tr('رتّب الرومات حسب الشيوع أو الأحدث','Sort rooms by popularity or newest')),
                const SizedBox(height: 12),
                if (visibleRooms.isEmpty && !widget.loading) _emptyRooms(hasFilters: selectedCountryCode != 'ALL'),
                if (visibleRooms.isNotEmpty) SizedBox(
                  height: 226,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: visibleRooms.length > 12 ? 12 : visibleRooms.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 13),
                    itemBuilder: (context, index) => _roomCard(visibleRooms[index], index),
                  ),
                ),
                if (widget.loading && visibleRooms.isEmpty) _loadingRooms(),
              ],
              if (selectedHomeTab != 2) ...[
                const SizedBox(height: 24),
                _sectionTitle(tr('أعضاء المجتمع','Community members'), tr('وجوه مألوفة وأصدقاء جدد','Friends and new faces')),
                const SizedBox(height: 13),
                if (people.isEmpty && !widget.loading) _emptyPeople(),
                if (people.isNotEmpty) SizedBox(
                  height: 120,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: people.length > 20 ? 20 : people.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (_, i) => _person(people[i]),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              if (demoMode) Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(tr('وضع المعاينة التجريبي: بيانات محلية فقط','Demo preview: local sample data only'),
                  textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Ink(
          height: 91,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xD9220F45), Color(0xE6170A2E)],
            ),
            border: Border.all(color: const Color(0x73C084FC), width: 1.2),
            boxShadow: [
              BoxShadow(color: const Color(0xFF9333EA).withOpacity(.20), blurRadius: 17, offset: const Offset(0, 6)),
              BoxShadow(color: const Color(0xFFF59E0B).withOpacity(.05), blurRadius: 12),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 25, color: const Color(0xFFFFD978)),
              const SizedBox(height: 8),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFFF8E9C5), fontSize: 10, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glow(Color color, Alignment alignment, double size) => Align(
    alignment: alignment,
    child: ImageFiltered(
      imageFilter: ui.ImageFilter.blur(sigmaX: 62, sigmaY: 62),
      child: Container(width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
    ),
  );

  Widget _featuredBanner() {
    if (_partyBanners.isEmpty) return _vipBanner();
    final banner = _partyBanners.first;
    return GestureDetector(
      onTap: widget.onCommunity,
      child: Container(
        height: 154,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(24),
          border: Border.all(color: HomeVisualTokens.gold.withOpacity(.58), width: 1.2),
          boxShadow: [BoxShadow(color: const Color(0xFF9333EA).withOpacity(.18), blurRadius: 20)]),
        child: Stack(fit: StackFit.expand, children: [
          Image.network(banner['image_url'].toString(), fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF211039), child: Icon(Icons.campaign_rounded, color: Color(0xFFFFD978), size: 38))),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft,
            colors: [Color(0xE6000000), Color(0x66000000), Colors.transparent]))),
          PositionedDirectional(start: 16, end: 16, bottom: 15, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((banner['title'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            Text((banner['caption'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ])),
        ]),
      ),
    );
  }

  Widget _homeTabs() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xB8170A2E),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: HomeVisualTokens.gold.withOpacity(.30)), 
    ),
    child: Row(children: [
      _homeTab(tr('ذات صلة','Related'), 0),
      _homeTab(tr('شائع','Popular'), 1),
      _homeTab(tr('حفلة','Party'), 2),
    ]),
  );

  Widget _homeTab(String label, int index) {
    final selected = selectedHomeTab == index;
    return Expanded(child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => selectedHomeTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: selected ? const LinearGradient(colors: [Color(0xFFFFE79A), Color(0xFFF59E0B)]) : null,
        ),
        child: Text(label, textAlign: TextAlign.center,
          style: TextStyle(color: selected ? const Color(0xFF24160A) : Colors.white70,
            fontWeight: FontWeight.w900, fontSize: 12)),
      ),
    ));
  }

  Widget _partyLanding() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Container(
      height: 154,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(0xFF54258A), Color(0xFF211039), Color(0xFF090316)]),
        border: Border.all(color: const Color(0x88C084FC)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.campaign_rounded, color: Color(0xFFFFD978), size: 28),
        const SizedBox(height: 8),
        Text(tr('حفلة Alfredo','Alfredo Party'), style: const TextStyle(color: Color(0xFFFFD978), fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        Text(tr('المنشورات والبنرات والإعلانات في مكان واحد','Posts, banners and announcements in one place'),
          style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ]),
    ),
    const SizedBox(height: 12),
    Row(children: [
      Expanded(child: _quickTile(icon: Icons.edit_rounded, title: tr('منشور جديد','New post'), onTap: () async {
        final result = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CreatePostScreen(english: widget.english)));
        if (result == true) await _loadPartyFeed();
      })),
      const SizedBox(width: 9),
      Expanded(child: _quickTile(icon: Icons.campaign_rounded, title: tr('إعلان حفلة','Event banner'), onTap: widget.onCommunity)),
    ]),
    const SizedBox(height: 18),
    _sectionTitle(tr('إعلانات الوكالات','Agency ads'), tr('إعلانات منشورة داخل Alfredo','Published ads inside Alfredo')),
    if (_partyLoading && _partyAds.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: Color(0xFFFFD978)))),
    if (!_partyLoading && _partyAds.isEmpty) _emptyParty(tr('ماكو إعلانات فعالة حالياً','No active ads right now')),
    ..._partyAds.take(8).map(_partyAd),
    const SizedBox(height: 10),
    _sectionTitle(tr('البنرات والإعلانات','Banners & announcements'), tr('الفعاليات والافتتاحات المنشورة','Published events and openings')),
    if (_partyLoading && _partyBanners.isEmpty) const Padding(
      padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: Color(0xFFFFD978))),
    ),
    if (!_partyLoading && _partyBanners.isEmpty) _emptyParty(tr('ماكو بنرات منشورة حالياً','No published banners yet')),
    ..._partyBanners.take(8).map(_partyBanner),
    const SizedBox(height: 10),
    _sectionTitle(tr('منشورات المجتمع','Community posts'), tr('آخر المشاركات والتفاعلات','Latest posts and reactions')),
    if (_partyLoading && _partyPosts.isEmpty) const Padding(
      padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: Color(0xFFFFD978))),
    ),
    if (!_partyLoading && _partyPosts.isEmpty) _emptyParty(tr('ماكو منشورات ظاهرة حالياً','No posts to show right now')),
    ..._partyPosts.take(12).map(_partyPost),
    Align(alignment: AlignmentDirectional.center, child: TextButton.icon(
      onPressed: widget.onCommunity,
      icon: const Icon(Icons.open_in_new_rounded),
      label: Text(tr('فتح ساحة المجتمع كاملة','Open full community')),
    )),
  ]);

  Widget _partyAd(Map<String, dynamic> ad) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: () => _showAgencyAdDetails(ad),
      borderRadius: BorderRadius.circular(17),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xD9170A2E),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0x88C084FC)),
        ),
        child: Row(children: [
          const Icon(Icons.campaign_rounded, color: Color(0xFFFFD978), size: 24),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              (ad['agencies']?['name'] ?? tr('إعلان وكالة','Agency ad')).toString(),
              style: const TextStyle(color: Color(0xFFFFD978), fontWeight: FontWeight.w900, fontSize: 11),
            ),
            const SizedBox(height: 4),
            Text(
              (ad['body'] ?? '').toString(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ])),
          if (ad['is_pinned'] == true)
            const Icon(Icons.push_pin_rounded, color: Color(0xFFD8B4FE), size: 15),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 18),
        ]),
      ),
    ),
  );

  Widget _tickerBar() => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: Container(
      height: 38,
      decoration: BoxDecoration(color: const Color(0xB8170A2E), border: Border.all(color: const Color(0x557C3AED)),
        borderRadius: BorderRadius.circular(13)),
      child: Stack(children: [
        Positioned.fill(child: Align(alignment: AlignmentDirectional.centerStart,
          child: Padding(padding: const EdgeInsetsDirectional.only(start: 10),
            child: const Icon(Icons.campaign_rounded, color: Color(0xFFFFD978), size: 17)))),
        Positioned.fill(child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 34, end: 10),
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: const Offset(-1, 0)).animate(_tickerController),
            child: Align(alignment: Alignment.centerLeft, child: Text(
              _partyAds.isEmpty
                ? tr('أهلاً بكم في Alfredo Chat، شاركوا لحظاتكم وانضموا إلى الرومات الصوتية.','Welcome to Alfredo Chat. Share moments and join voice rooms.')
                : _partyAds.map((a) => (a['body'] ?? '').toString()).where((v) => v.trim().isNotEmpty).join('   •   '),
              maxLines: 1, softWrap: false, overflow: TextOverflow.visible,
              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
            )),
          ),
        )),
      ]),
    ),
  );

  Widget _emptyParty(String message) => Container(
    padding: const EdgeInsets.all(18),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(color: const Color(0xB8170A2E), borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0x557C3AED))),
    child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 11)),
  );

  Widget _partyBanner(Map<String, dynamic> banner) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: const Color(0xD9170A2E), borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0x667C3AED))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 160, child: Stack(fit: StackFit.expand, children: [
        Image.network(banner['image_url'].toString(), fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF211039), child: Icon(Icons.campaign_rounded, color: Color(0xFFFFD978), size: 38))),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xE6000000)]))),
        PositionedDirectional(start: 14, end: 14, bottom: 12, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((banner['title'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
          Text((banner['caption'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 10)),
        ])),
      ])),
      Padding(padding: const EdgeInsets.all(11), child: Row(children: [
        const Icon(Icons.event_rounded, color: Color(0xFFFFD978), size: 16),
        const SizedBox(width: 6),
        Expanded(child: Text((banner['venue'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 10))),
        Text((banner['creator']?['display_name'] ?? '').toString(), style: const TextStyle(color: Color(0xFFD8B4FE), fontSize: 10)),
      ])),
    ]),
  );

  Widget _partyPost(Map<String, dynamic> post) {
    final author = post['author'] as Map<String, dynamic>?;
    final media = (post['media_url'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: const Color(0xD9170A2E), borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x557C3AED))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 16, backgroundImage: (author?['avatar_url'] ?? '').toString().isNotEmpty ? NetworkImage(author!['avatar_url'].toString()) : null,
            child: (author?['avatar_url'] ?? '').toString().isEmpty ? const Icon(Icons.person, size: 17) : null),
          const SizedBox(width: 8),
          Expanded(child: Text((author?['display_name'] ?? tr('عضو','Member')).toString(),
            style: const TextStyle(color: Color(0xFFFFD978), fontWeight: FontWeight.w800, fontSize: 11))),
          if (post['is_pinned'] == true) const Icon(Icons.push_pin_rounded, color: Color(0xFFFFD978), size: 15),
        ]),
        if ((post['body'] ?? '').toString().isNotEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(post['body'].toString(), maxLines: 5, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.5)),
        ),
        if (media.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(13),
          child: Image.network(media, width: double.infinity, height: 170, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink())),
        Row(children: [
          const Icon(Icons.favorite_border_rounded, color: Color(0xFFFFD978), size: 15),
          const SizedBox(width: 5),
          Text((post['likes_count'] ?? 0).toString(), style: const TextStyle(color: Colors.white60, fontSize: 10)),
          const Spacer(),
          TextButton(onPressed: widget.onCommunity, child: Text(tr('التعليقات والتفاعل','Comments & reactions'),
            style: const TextStyle(color: Color(0xFFD8B4FE), fontSize: 10))),
        ]),
      ]),
    );
  }

  Widget _topBar() {
    final avatar = widget.profile['avatar_url']?.toString();
    final coins = widget.progress['wallet_balance'] ?? widget.progress['coins'] ?? widget.progress['coin_balance'] ?? '—';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: light ? Colors.white.withOpacity(.82) : const Color(0xC2170A2E),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: light
              ? const Color(0xFFD9C79F)
              : HomeVisualTokens.gold.withOpacity(.42),
          width: 1,
        ),
        boxShadow: light
            ? const []
            : [
                BoxShadow(
                  color: HomeVisualTokens.violet.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 7),
                ),
                BoxShadow(
                  color: HomeVisualTokens.gold.withOpacity(.05),
                  blurRadius: 12,
                ),
              ],
      ),
      child: Row(children: [
        _roundAction(Icons.home_rounded, HomeVisualTokens.gold, () => setState(() => selectedHomeTab = 0)),
        const SizedBox(width: 7),
        _roundAction(Icons.search_rounded, HomeVisualTokens.violet, widget.onSearch),
        const SizedBox(width: 9),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.auto_awesome_rounded, color: HomeVisualTokens.gold, size: 15),
              const SizedBox(width: 5),
              Text('Alfredo Chat', style: TextStyle(
                color: HomeVisualTokens.gold, fontSize: 17, fontWeight: FontWeight.w900,
                letterSpacing: .25, shadows: [Shadow(color: HomeVisualTokens.gold.withOpacity(.28), blurRadius: 12)],
              )),
            ]),
            const SizedBox(height: 2),
            Text('${tr('أهلاً،','Welcome, ')}${widget.account}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600)),
          ],
        )),
        const SizedBox(width: 5),
        _roundAction(Icons.notifications_none_rounded, HomeVisualTokens.gold, widget.onNotifications),
        const SizedBox(width: 5),
        _roundAction(Icons.language_rounded, HomeVisualTokens.gold, widget.onLanguage),
        const SizedBox(width: 6),
        _coinPill(coins.toString()),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: widget.onProfile,
          onLongPress: kDebugMode ? () => setState(() => demoMode = !demoMode) : null,
          child: _avatar(avatar, widget.account, 44, online: true, seed: widget.profile['user_code']?.toString() ?? widget.account),
        ),
      ]),
    );
  }

  Widget _vipBanner() => GestureDetector(
    onTap: widget.onVip,
    child: Container(
      height: 154,
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(0xFF2E1065), Color(0xFF170A2E), Color(0xFF090316)],
          stops: [0, .56, 1],
        ),
        border: Border.all(color: HomeVisualTokens.gold.withOpacity(.52), width: 1.4),
        boxShadow: [
          BoxShadow(color: const Color(0xFF9333EA).withOpacity(.30), blurRadius: 28, offset: const Offset(0, 10)),
          BoxShadow(color: HomeVisualTokens.gold.withOpacity(.08), blurRadius: 20),
        ],
      ),
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(right: -22, top: -35, child: Icon(Icons.auto_awesome_rounded, size: 150, color: HomeVisualTokens.violet.withOpacity(.10))),
        Positioned(left: -13, bottom: -48, child: Container(width: 142, height: 142,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: HomeVisualTokens.gold.withOpacity(.10), width: 10)))),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.workspace_premium_rounded, color: HomeVisualTokens.gold, size: 16),
              const SizedBox(width: 6),
              Text('ALFREDO  •  VIP', style: TextStyle(color: HomeVisualTokens.gold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
            ]),
            const SizedBox(height: 8),
            Text(tr('عالمك الاجتماعي، بطابع ملكي','Your social world, with a royal touch'),
              maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.2, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(tr('غرف صوتية، أصدقاء ولحظات تجمعنا','Voice rooms, friends and moments together'),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFD8C9E8), fontSize: 10)),
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFD978), Color(0xFFE6A83F)]),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.22), blurRadius: 12)],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(tr('اكتشف مزايا VIP','Explore VIP perks'), style: const TextStyle(color: Color(0xFF39234D), fontSize: 10, fontWeight: FontWeight.w900)),
                const SizedBox(width: 6),
                const Icon(Icons.arrow_forward_rounded, color: Color(0xFF39234D), size: 14),
              ]),
            ),
          ])),
          const SizedBox(width: 8),
          Container(width: 82, height: 82,
            decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: RadialGradient(colors: [HomeVisualTokens.gold.withOpacity(.24), HomeVisualTokens.violet.withOpacity(.10), Colors.transparent]),
              border: Border.all(color: HomeVisualTokens.gold.withOpacity(.55), width: 1.2),
              boxShadow: [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.14), blurRadius: 20)],
            ),
            child: const Icon(Icons.workspace_premium_rounded, color: HomeVisualTokens.gold, size: 48)),
        ]),
      ]),
    ),
  );


  Widget _countryStrip() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle(tr('استكشف حسب الدولة','Explore by country'), tr('اختر مجتمعك','Choose your community')),
      const SizedBox(height: 10),
      SizedBox(height: 68, child: ListView(scrollDirection: Axis.horizontal, children: [
        _countryChip('🌍', tr('الكل','All'), selectedCountryCode=='ALL', () => setState(() { selectedCountryCode='ALL'; selectedCountryName=tr('كل الدول','All countries'); selectedCountryFlag='🌍'; })),
        const SizedBox(width: 9),
        _countryChip('🇮🇶', tr('العراق','Iraq'), selectedCountryCode=='IQ', () => setState(() { selectedCountryCode='IQ'; selectedCountryName=tr('العراق','Iraq'); selectedCountryFlag='🇮🇶'; })),
        const SizedBox(width: 9),
        _countryChip('🇸🇦', tr('السعودية','Saudi Arabia'), selectedCountryCode=='SA', () => setState(() { selectedCountryCode='SA'; selectedCountryName=tr('السعودية','Saudi Arabia'); selectedCountryFlag='🇸🇦'; })),
        const SizedBox(width: 9),
        _countryChip('🇾🇪', tr('اليمن','Yemen'), selectedCountryCode=='YE', () => setState(() { selectedCountryCode='YE'; selectedCountryName=tr('اليمن','Yemen'); selectedCountryFlag='🇾🇪'; })),
        const SizedBox(width: 9),
        _countryChip('🇰🇼', tr('الكويت','Kuwait'), selectedCountryCode=='KW', () => setState(() { selectedCountryCode='KW'; selectedCountryName=tr('الكويت','Kuwait'); selectedCountryFlag='🇰🇼'; })),
        const SizedBox(width: 9),
        _countryChip('🇦🇪', tr('الإمارات','UAE'), selectedCountryCode=='AE', () => setState(() { selectedCountryCode='AE'; selectedCountryName=tr('الإمارات','UAE'); selectedCountryFlag='🇦🇪'; })),
        const SizedBox(width: 9),
        _countryChip('🇪🇬', tr('مصر','Egypt'), selectedCountryCode=='EG', () => setState(() { selectedCountryCode='EG'; selectedCountryName=tr('مصر','Egypt'); selectedCountryFlag='🇪🇬'; })),
        const SizedBox(width: 9),
        _countryChip('🌐', tr('دول أكثر','More'), selectedCountryCode != 'ALL' && !['IQ','SA','YE','KW','AE','EG'].contains(selectedCountryCode), () => showCountryPicker(
          context: context, showPhoneCode: false,
          countryListTheme: CountryListThemeData(
            backgroundColor: HomeVisualTokens.surface,
            textStyle: const TextStyle(color: Colors.white),
            searchTextStyle: const TextStyle(color: Colors.white),
            inputDecoration: InputDecoration(
              hintText: tr('ابحث عن دولة','Search country'),
              hintStyle: const TextStyle(color: Colors.white54),
              filled: true, fillColor: HomeVisualTokens.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          onSelect: (country) => setState(() {
            selectedCountryCode=country.countryCode;
            selectedCountryName=country.name;
            selectedCountryFlag=country.flagEmoji;
          }),
        )),
      ])),
      if (selectedCountryCode != 'ALL')
        Padding(padding: const EdgeInsets.only(top: 2), child: Text('$selectedCountryFlag  $selectedCountryName', style: TextStyle(color: HomeVisualTokens.gold, fontSize: 11, fontWeight: FontWeight.w800))),
    ]);
  }

  Widget _countryChip(String flag, String label, bool selected, VoidCallback onTap) => InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(16),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180), width: 72,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF40116A).withOpacity(.72) : const Color(0xFF160D20).withOpacity(.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: selected ? HomeVisualTokens.gold : const Color(0xFF63318A).withOpacity(.65), width: selected ? 1.5 : 1),
        boxShadow: selected ? [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.13), blurRadius: 12)] : null,
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(flag, style: const TextStyle(fontSize: 23)),
        const SizedBox(height: 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: selected ? HomeVisualTokens.gold : ink, fontSize: 9, fontWeight: FontWeight.w800)),
      ]),
    ),
  );

  Widget _sortChips() {
    final labels = [tr('شائع','Popular'), tr('جديد','New')];
    final icons = [Icons.local_fire_department_rounded, Icons.fiber_new_rounded];
    final values = ['popular', 'new'];
    return SizedBox(height: 42, child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: labels.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final selected = selectedRoomSort == values[i];
        return GestureDetector(
          onTap: () => setState(() => selectedRoomSort = values[i]),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: selected ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFFD97706)]) : null,
              color: selected ? null : (light ? Colors.white.withOpacity(.82) : HomeVisualTokens.darkGlass),
              boxShadow: selected ? [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.20), blurRadius: 13, offset: const Offset(0, 5))] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icons[i], size: 14, color: selected ? const Color(0xFF32105F) : muted),
              const SizedBox(width: 6),
              Text(labels[i], style: TextStyle(color: selected ? const Color(0xFF32105F) : ink, fontSize: 11, fontWeight: FontWeight.w900)),
            ]),
          ),
        );
      },
    ));
  }

  Widget _sectionTitle(String title, String subtitle) => Row(children: [
    Container(
      width: 3, height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: const LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [HomeVisualTokens.gold, HomeVisualTokens.violet],
        ),
        boxShadow: [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.18), blurRadius: 8)],
      ),
    ),
    const SizedBox(width: 9),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w900, height: 1.2)),
      const SizedBox(height: 2),
      Text(subtitle, style: TextStyle(color: muted, fontSize: 10)),
    ])),
    if (title == tr('الرومات المباشرة','Live rooms'))
      TextButton(
        onPressed: widget.onOpenRooms,
        style: TextButton.styleFrom(
          foregroundColor: HomeVisualTokens.gold,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          visualDensity: VisualDensity.compact,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('عرض الكل','See all'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
          const SizedBox(width: 3),
          const Icon(Icons.chevron_right_rounded, size: 16),
        ]),
      ),
  ]);

  Widget _roomCard(Map<String, dynamic> room, int index) {
    final id = (room['id'] ?? room['id_seed'] ?? index).toString();
    final members = (room['members'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final cover = room['cover_url']?.toString() ?? '';
    final palette = HomeVisualTokens.roomGradients[_stableHash(id) % HomeVisualTokens.roomGradients.length];
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : .94, end: 1),
      duration: reduceMotion ? Duration.zero : Duration(milliseconds: 230 + (index * 28)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Transform.scale(scale: value, child: child),
      child: GestureDetector(
        onTap: demoMode || (room['status']?.toString() != 'open') ? null : () => widget.onOpenRoom(room),
        child: Container(
          width: 318,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: HomeVisualTokens.gold.withOpacity(.62), width: 1.25),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(light ? .08 : .23), blurRadius: 22, offset: const Offset(0, 12)),
              BoxShadow(color: const Color(0xFF9333EA).withOpacity(light ? .10 : .28), blurRadius: 22, spreadRadius: .5, offset: const Offset(0, 2)),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(fit: StackFit.expand, children: [
            if (cover.isNotEmpty) Image.network(cover, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _roomFallback(palette, room['name']?.toString() ?? 'A'))
            else _roomFallback(palette, room['name']?.toString() ?? 'A'),
            DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Colors.black.withOpacity(.02), Colors.black.withOpacity(.10), Colors.black.withOpacity(.82)],
              stops: const [0,.45,1],
            ))),
            Positioned(top: 13, right: 13, child: room['status']?.toString() == 'open' ? _liveBadge() : _closedBadge()),
            if (room['is_locked'] == true)
              Positioned(top: 13, left: 13, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF160D20).withOpacity(.88),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: HomeVisualTokens.gold.withOpacity(.55)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock_rounded, color: HomeVisualTokens.gold, size: 11),
                  const SizedBox(width: 4),
                  Text(tr('خاص','PRIVATE'), style: const TextStyle(
                    color: HomeVisualTokens.gold, fontSize: 9, fontWeight: FontWeight.w900,
                  )),
                ]),
              )),
            Positioned(left: 14, bottom: 15, right: 14, child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text((room['name'] ?? tr('روم صوتي','Voice room')).toString(),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  Row(children: [
                    _miniAvatars(members),
                    const SizedBox(width: 7),
                    Text('${room['member_count'] ?? members.length} ${tr('متصل','connected')}',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                  ]),
                ])),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
              ],
            )),
          ]),
        ),
      ),
    );
  }

  Widget _roomFallback(List<Color> colors, String name) => Container(
    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)),
    child: Center(child: Text(name.trim().isEmpty ? 'A' : name.trim().characters.first.toUpperCase(),
      style: TextStyle(color: Colors.white.withOpacity(.22), fontSize: 112, fontWeight: FontWeight.w900))),
  );

  Widget _closedBadge() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: const Color(0xFF160D20).withOpacity(.88),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: Colors.white24, width: .9),
    ),
    child: Text(tr('غير متاح حالياً','NOT AVAILABLE'),
      style: const TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w900)),
  );

  Widget _liveBadge() => TweenAnimationBuilder<double>(
    tween: Tween(begin: .92, end: 1),
    duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 850),
    curve: Curves.easeInOut,
    builder: (_, v, child) => Transform.scale(scale: v, child: child),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF160D20).withOpacity(.88),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: HomeVisualTokens.gold.withOpacity(.78), width: .9),
        boxShadow: [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.18), blurRadius: 12)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 6, height: 6,
          decoration: BoxDecoration(
            color: const Color(0xFF62E6A5),
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: const Color(0xFF62E6A5).withOpacity(.65), blurRadius: 7)],
          ),
        ),
        const SizedBox(width: 6),
        Text(tr('مباشر','LIVE'), style: const TextStyle(color: HomeVisualTokens.gold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .5)),
      ]),
    ),
  );

  Widget _miniAvatars(List<Map<String, dynamic>> members) => SizedBox(
    width: 59, height: 25,
    child: Stack(children: List.generate(members.take(3).length, (i) {
      final p = members[i]['profile'] as Map<String, dynamic>? ?? members[i];
      return Positioned(left: i * 17, child: Container(
        width: 25, height: 25, padding: const EdgeInsets.all(1.5),
        decoration: const BoxDecoration(shape: BoxShape.circle,
          gradient: const LinearGradient(colors: [Color(0xFF7134C8), Color(0xFFD7A64A)])),
        child: ClipOval(child: _avatarImage(p['avatar_url']?.toString(), p['display_name']?.toString() ?? 'A', seed: p['user_id']?.toString() ?? p['user_code']?.toString() ?? p['display_name']?.toString() ?? 'guest')),
      ));
    })),
  );

  Widget _person(Map<String, dynamic> person) {
    final name = (person['display_name'] ?? 'مستخدم #${person['user_code'] ?? ''}').toString();
    return GestureDetector(
      onTap: () { if (!demoMode) widget.onMember(person); },
      child: SizedBox(width: 70, child: Column(children: [
        _avatar(person['avatar_url']?.toString(), name, 58, online: person['is_online'] == true, seed: person['user_id']?.toString() ?? person['user_code']?.toString() ?? name),
        const SizedBox(height: 7),
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w700)),
        if ((person['support_level'] ?? 1) is num)
          Text('Lv.${person['support_level'] ?? 1}', style: const TextStyle(color: HomeVisualTokens.gold, fontSize: 9)),
      ])),
    );
  }

  Widget _avatar(String? url, String name, double size, {bool online = false, String? seed}) => Stack(
    children: [
      RoyalAvatarFrame(
        size: size,
        accent: HomeVisualTokens.gold,
        child: _avatarImage(url, name, seed: seed),
      ),
      if (online) Positioned(bottom: 1, right: 1, child: Container(
        width: size * .23, height: size * .23,
        decoration: BoxDecoration(shape: BoxShape.circle, color: HomeVisualTokens.statusGold,
          border: Border.all(color: light ? Colors.white : HomeVisualTokens.midnightBottom, width: 2)),
      )),
    ],
  );

  Widget _avatarImage(String? url, String name, {String? seed}) {
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    final hue = _stableHash(seed ?? name) % 360;
    if (url != null && url.isNotEmpty) return Image.network(url, fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => _initial(initial, hue));
    return _initial(initial, hue);
  }

  Widget _initial(String initial, int hue) => Container(
    color: HSLColor.fromAHSL(1, hue.toDouble(), .42, .36).toColor(),
    alignment: Alignment.center,
    child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
  );

  Widget _coinPill(String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(color: HomeVisualTokens.gold.withOpacity(light ? .22 : .16),
      borderRadius: BorderRadius.circular(24), border: Border.all(color: HomeVisualTokens.gold.withOpacity(.25))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.monetization_on_rounded, color: HomeVisualTokens.gold, size: 17),
      const SizedBox(width: 4),
      Text(value, style: TextStyle(color: light ? const Color(0xFF77510B) : HomeVisualTokens.gold, fontWeight: FontWeight.w900, fontSize: 11)),
    ]),
  );

  Widget _roundAction(IconData icon, Color color, VoidCallback onTap) => Material(
    color: color.withOpacity(light ? .12 : .14), shape: const CircleBorder(),
    child: InkWell(customBorder: const CircleBorder(), onTap: onTap,
      child: SizedBox(width: 43, height: 43, child: Icon(icon, color: color, size: 21))),
  );

  Widget _gradientButton(String label, VoidCallback onTap, {bool compact = false}) => _PressScale(
    onTap: onTap,
    child: Container(height: compact ? 40 : 52, padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(40),
        gradient: const LinearGradient(colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFFD97706)]),
        boxShadow: [BoxShadow(color: HomeVisualTokens.gold.withOpacity(.20), blurRadius: 17, offset: const Offset(0, 6))]),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: const TextStyle(color: Color(0xFF32105F), fontWeight: FontWeight.w900, fontSize: 12)),
        const SizedBox(width: 7), const Icon(Icons.arrow_forward_rounded, color: Color(0xFF32105F), size: 16),
      ]),
    ),
  );

  Widget _glassCard({required Widget child, EdgeInsets padding = const EdgeInsets.all(18)}) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(padding: padding, decoration: _glass(), child: child)),
  );

  BoxDecoration _glass({double radius = 22}) => BoxDecoration(
    color: light ? HomeVisualTokens.lightGlass : HomeVisualTokens.darkGlass,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [BoxShadow(color: Colors.black.withOpacity(light ? .04 : .13), blurRadius: 20, offset: const Offset(0, 9))],
  );

  Widget _emptyRooms({bool hasFilters = false}) => _glassCard(child: Column(children: [
    Icon(hasFilters ? Icons.filter_alt_off_rounded : Icons.graphic_eq_rounded, size: 42, color: HomeVisualTokens.gold),
    const SizedBox(height: 9),
    Text(
      hasFilters ? tr('ماكو رومات ضمن هذي الدولة حالياً','No rooms in this country right now') : tr('المكان ينتظر أول حكاية','This space is waiting for its first story'),
      style: TextStyle(color: ink, fontWeight: FontWeight.w800),
    ),
    const SizedBox(height: 5),
    Text(
      hasFilters ? tr('جرّب دولة ثانية أو اعرض كل الرومات.','Try another country or show all rooms.') : tr('أنشئ غرفة وابدأ جمعتك الأولى.','Create a room and host your first gathering.'),
      textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11),
    ),
    const SizedBox(height: 13),
    _gradientButton(
      hasFilters ? tr('إلغاء التصفية','Clear filters') : tr('أنشئ أول غرفة','Create your first room'),
      hasFilters ? () => setState(() { selectedRoomSort = 'popular'; selectedCountryCode = 'ALL'; selectedCountryName = tr('كل الدول','All countries'); selectedCountryFlag = '🌍'; }) : widget.onOpenRooms,
      compact: true,
    ),
  ]));

  Widget _emptyPeople() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(children: [
      const Icon(Icons.groups_rounded, size: 30, color: HomeVisualTokens.statusGold),
      const SizedBox(width: 10),
      Expanded(child: Text(tr('مجتمعك يكبر بوجودك. كن أول من يرحّب بالأصدقاء.','Your community grows with you. Be the first to welcome friends.'),
        style: TextStyle(color: muted, fontSize: 11))),
    ]),
  );

  Widget _loadingRooms() => SizedBox(height: 210, child: ListView.builder(
    scrollDirection: Axis.horizontal, itemCount: 3,
    itemBuilder: (_, __) => Container(width: 300, margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(colors: [muted.withOpacity(.10), muted.withOpacity(.22), muted.withOpacity(.10)])),
    ),
  ));
}

int _stableHash(String value) {
  var hash = 0;
  for (final unit in value.codeUnits) { hash = (hash * 31 + unit) & 0x7fffffff; }
  return hash;
}

class _PressScale extends StatefulWidget {
  const _PressScale({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override State<_PressScale> createState() => _PressScaleState();
}
class _PressScaleState extends State<_PressScale> {
  bool pressed = false;
  @override Widget build(BuildContext context) => GestureDetector(
    onTapDown: (_) => setState(() => pressed = true),
    onTapCancel: () => setState(() => pressed = false),
    onTapUp: (_) { setState(() => pressed = false); HapticFeedback.lightImpact(); widget.onTap(); },
    child: AnimatedScale(
      scale: pressed && !MediaQuery.of(context).disableAnimations ? .96 : 1,
      duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 180),
      child: widget.child,
    ),
  );
}
