import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/app_theme.dart';
import '../widgets/royal_avatar_frame.dart';
import 'follow_lists_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.english,
    required this.accountName,
    required this.profile,
    required this.progress,
    required this.followers,
    required this.following,
    required this.role,
    required this.onEdit,
    required this.onAssets,
    required this.onSupport,
    required this.onVip,
    required this.onNotifications,
    required this.onSettings,
    required this.onAdmin,
    required this.onAgency,
    required this.onGames,
    required this.onStore,
    required this.onProgressHub,
    required this.onSupportCenter,
  });

  final bool english;
  final String accountName, role;
  final Map<String, dynamic> profile, progress;
  final int followers, following;
  final VoidCallback onEdit, onAssets, onSupport, onVip, onNotifications, onSettings, onAdmin, onAgency, onGames, onStore, onProgressHub, onSupportCenter;

  static const gold = AlfredoTokens.gold;
  static const purple = AlfredoTokens.primary;
  static const muted = AlfredoTokens.textSecondary;
  static const deep = AlfredoTokens.background;
  static const panel = AlfredoTokens.surface;

  String tr(String arabic, String englishText) => english ? englishText : arabic;

  @override
  Widget build(BuildContext context) {
    final avatar = profile['avatar_url']?.toString() ?? '';
    final cover = profile['cover_url']?.toString() ?? '';
    final code = (profile['user_code'] ?? '').toString();
    final bio = (profile['bio'] ?? '').toString().trim();
    final vip = (progress['vip_level'] as num?)?.toInt() ?? 1;
    final level = (progress['support_level'] as num?)?.toInt() ?? 1;
    final points = (progress['support_points'] as num?)?.toInt() ?? 0;
    final vipPoints = (progress['vip_points'] as num?)?.toInt() ?? 0;
    final frame = (profile['profile_frame'] ?? 'default').toString();
    final frameColor = switch (frame) {
      'gold' || 'frame_solar_flare' => gold,
      'purple' || 'frame_void_crown' => const Color(0xFFB78AFF),
      'diamond' => const Color(0xFF7BD9FF),
      _ => vip > 1 ? gold : purple,
    };

    return Directionality(
      textDirection: english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 258,
              elevation: 0,
              backgroundColor: deep,
              title: Text(tr('ملفي الشخصي', 'My profile'), style: const TextStyle(fontWeight: FontWeight.w900)),
              actions: [
                IconButton(
                  tooltip: tr('الإعدادات', 'Settings'),
                  onPressed: onSettings,
                  icon: const Icon(Icons.settings_rounded, color: gold),
                ),
                const SizedBox(width: 4),
              ],
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (cover.isNotEmpty)
                      Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _coverArt())
                    else
                      _coverArt(),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            deep.withValues(alpha: .10),
                            deep.withValues(alpha: .34),
                            deep.withValues(alpha: .94),
                            Theme.of(context).scaffoldBackgroundColor,
                          ],
                          stops: const [0, .42, .82, 1],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 92,
                      start: 18,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: deep.withValues(alpha: .72),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: gold.withValues(alpha: .55)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.auto_awesome_rounded, color: gold, size: 14),
                          const SizedBox(width: 7),
                          Text(
                            tr('مساحتك الخاصة', 'YOUR ALFREDO SPACE'),
                            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .8),
                          ),
                        ]),
                      ),
                    ),
                    PositionedDirectional(
                      bottom: 24,
                      end: 20,
                      child: Icon(Icons.graphic_eq_rounded, size: 92, color: Colors.white.withValues(alpha: .07)),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Transform.translate(
                offset: const Offset(0, -38),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _identityCard(
                        context,
                        avatar: avatar,
                        frameColor: frameColor,
                        frame: frame,
                        vip: vip,
                        code: code,
                      ),
                      const SizedBox(height: 15),
                      _bioCard(context, bio),
                      const SizedBox(height: 16),
                      _sectionHeading(tr('إحصائياتي', 'My statistics'), tr('وجودك داخل مجتمع Alfredo', 'Your place in the Alfredo community')),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(child: _stat(context, followers.toString(), tr('المتابعون', 'Followers'), Icons.groups_rounded, () => _openFollows(context, true))),
                        const SizedBox(width: 9),
                        Expanded(child: _stat(context, following.toString(), tr('أتابع', 'Following'), Icons.person_add_alt_1_rounded, () => _openFollows(context, false))),
                        const SizedBox(width: 9),
                        Expanded(child: _stat(context, vipPoints.toString(), tr('نقاط VIP', 'VIP points'), Icons.stars_rounded, onVip)),
                      ]),
                      const SizedBox(height: 18),
                      _supportProgress(level, points),
                      const SizedBox(height: 22),
                      _sectionHeading(tr('مركز حسابي', 'My account hub'), tr('اختصاراتك ومقتنياتك', 'Your shortcuts and collection')),
                      const SizedBox(height: 11),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: .96,
                        children: [
                          _shortcut(context, Icons.inventory_2_rounded, tr('ممتلكاتي', 'My assets'), tr('إطارات وشارات', 'Frames and badges'), onAssets),
                          _shortcut(context, Icons.workspace_premium_rounded, 'VIP', tr('المستويات والمكافآت', 'Levels and rewards'), onVip),
                          _shortcut(context, Icons.support_agent_rounded, tr('الدعم', 'Support'), tr('مستوى الدعم', 'Support level'), onSupport),
                          _shortcut(context, Icons.notifications_active_rounded, tr('الإشعارات', 'Notifications'), tr('آخر التنبيهات', 'Recent alerts'), onNotifications),
                          _shortcut(context, Icons.settings_rounded, tr('الإعدادات', 'Settings'), tr('تفضيلات الحساب', 'Account preferences'), onSettings),
                          _shortcut(context, Icons.person_add_alt_1_rounded, tr('دعوة صديق', 'Invite friend'), tr('انسخ رمز الدعوة', 'Copy invite code'), () => _copyInvite(context, code)),
                          _shortcut(context, Icons.business_center_rounded, tr('الوكالات', 'Agencies'), tr('الانضمام وإدارة الوكالة', 'Join and manage agencies'), onAgency),
                          _shortcut(context, Icons.sports_esports_rounded, tr('الألعاب', 'Games'), tr('لودو وجاكارو وأونو', 'Ludo, Jackaroo and UNO'), onGames),
                          _shortcut(context, Icons.shopping_bag_rounded, tr('المتجر والمحفظة', 'Store & wallet'), tr('الهدايا والعملات والمقتنيات', 'Gifts, coins and items'), onStore),
                          _shortcut(context, Icons.emoji_events_rounded, tr('الإنجازات والمهام', 'Achievements & tasks'), tr('نقاطك وتقدمك والفعاليات', 'Points, progress and events'), onProgressHub),
                          _shortcut(context, Icons.support_agent_rounded, tr('مركز الدعم', 'Support Center'), tr('تواصل خاص مع فريق الدعم', 'Private contact with support'), onSupportCenter),
                        ],
                      ),
                      if (role == 'support' || role == 'admin' || role == 'super_admin') ...[
                        const SizedBox(height: 22),
                        _sectionHeading(tr('الإدارة', 'Administration'), tr('أدوات فريق الإدارة', 'Staff tools')),
                        const SizedBox(height: 10),
                        _adminTile(context),
                      ],
                      const SizedBox(height: 48),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverArt() => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF672BA0), Color(0xFF28113F), Color(0xFF090510)],
      ),
    ),
    child: Stack(children: [
      PositionedDirectional(top: 24, end: 22, child: Icon(Icons.auto_awesome_rounded, size: 82, color: gold.withValues(alpha: .14))),
      PositionedDirectional(bottom: 40, start: 30, child: Icon(Icons.graphic_eq_rounded, size: 108, color: Colors.white.withValues(alpha: .08))),
      PositionedDirectional(top: 75, start: 120, child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .05), width: 1.2)))),
    ]),
  );

  Widget _identityCard(
    BuildContext context, {
    required String avatar,
    required Color frameColor,
    required String frame,
    required int vip,
    required String code,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 17),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: gold.withValues(alpha: .30)),
        boxShadow: [BoxShadow(color: purple.withValues(alpha: .12), blurRadius: 22, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          GestureDetector(
            onTap: onEdit,
            child: Stack(clipBehavior: Clip.none, children: [
              RoyalAvatarFrame(
                size: 92,
                accent: frameColor,
                active: vip > 1 || frame != 'default',
                animated: frame.startsWith('frame_'),
                child: avatar.isNotEmpty
                    ? Image.network(avatar, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _avatarFallback())
                    : _avatarFallback(),
              ),
              PositionedDirectional(
                bottom: 0,
                end: 0,
                child: Container(
                  width: 29,
                  height: 29,
                  decoration: BoxDecoration(
                    color: gold,
                    shape: BoxShape.circle,
                    border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2.5),
                  ),
                  child: const Icon(Icons.edit_rounded, color: Color(0xFF28113F), size: 14),
                ),
              ),
            ]),
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: Text(tr('تعديل الملف', 'Edit profile')),
            style: FilledButton.styleFrom(
              backgroundColor: purple.withValues(alpha: .18),
              foregroundColor: gold,
              side: BorderSide(color: gold.withValues(alpha: .48)),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
            ),
          ),
        ]),
        const SizedBox(height: 13),
        Text(accountName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: .1)),
        const SizedBox(height: 9),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          InkWell(
            onTap: code.isEmpty ? null : () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم نسخ رقم العضوية', 'Member ID copied'))));
              }
            },
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: purple.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: purple.withValues(alpha: .42)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.copy_rounded, size: 12, color: gold),
                const SizedBox(width: 6),
                Text('ID: ' + code, style: const TextStyle(fontSize: 10, color: muted, fontWeight: FontWeight.w700)),
                const SizedBox(width: 5),
                const Icon(Icons.verified_rounded, size: 13, color: gold),
              ]),
            ),
          ),
          _vipBadge(vip),
        ]),
      ]),
    );
  }

  Widget _avatarFallback() => Container(
    color: const Color(0xFF28143D),
    alignment: Alignment.center,
    child: const Icon(Icons.person_rounded, color: gold, size: 43),
  );

  Widget _vipBadge(int level) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF76501C), Color(0xFF342044), Color(0xFF76501C)]),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: gold.withValues(alpha: .82)),
      boxShadow: [BoxShadow(color: gold.withValues(alpha: .12), blurRadius: 10)],
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.workspace_premium_rounded, color: gold, size: 15),
      const SizedBox(width: 6),
      Text('VIP ' + level.toString(), style: const TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 11)),
    ]),
  );

  Widget _bioCard(BuildContext context, String bio) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: purple.withValues(alpha: .24)),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: purple.withValues(alpha: .16), borderRadius: BorderRadius.circular(11)),
        child: const Icon(Icons.format_quote_rounded, color: gold, size: 19),
      ),
      const SizedBox(width: 11),
      Expanded(
        child: Text(
          bio.isEmpty ? tr('أضف نبذة قصيرة تعرّف بيك وتخلي الآخرين يعرفونك أكثر.', 'Add a short bio so people can get to know you.') : bio,
          style: const TextStyle(color: muted, fontSize: 12, height: 1.65),
        ),
      ),
    ]),
  );

  Widget _sectionHeading(String title, String subtitle) => Row(children: [
    Container(
      width: 4,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [gold, purple]),
      ),
    ),
    const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      const SizedBox(height: 3),
      Text(subtitle, style: const TextStyle(color: muted, fontSize: 10)),
    ])),
    const Icon(Icons.auto_awesome_rounded, color: gold, size: 17),
  ]);

  Widget _stat(BuildContext context, String value, String label, IconData icon, VoidCallback onTap) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(17),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: gold.withValues(alpha: .20)),
        ),
        child: Column(children: [
          Icon(icon, color: gold, size: 19),
          const SizedBox(height: 7),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w700)),
        ]),
      ),
    ),
  );

  Widget _supportProgress(int level, int points) {
    final progressValue = (points % 2500) / 2500;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF32164E), Color(0xFF160D26)]),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: purple.withValues(alpha: .55)),
        boxShadow: [BoxShadow(color: purple.withValues(alpha: .12), blurRadius: 20, offset: const Offset(0, 7))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Color(0xFFFFE7A3), Color(0xFFB7791F)]),
              boxShadow: [BoxShadow(color: gold.withValues(alpha: .18), blurRadius: 12)],
            ),
            child: const Icon(Icons.diamond_rounded, color: Color(0xFF32164E), size: 24),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('مستوى الدعم ', 'Support level ') + level.toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 3),
            Text(tr('تقدّمك نحو المستوى التالي', 'Progress to the next level'), style: const TextStyle(color: Color(0xFFD8C9E8), fontSize: 10)),
          ])),
          Text(points.toString() + ' XP', style: const TextStyle(color: gold, fontSize: 12, fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 15),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: progressValue,
            minHeight: 9,
            backgroundColor: Colors.white.withValues(alpha: .12),
            color: gold,
          ),
        ),
        const SizedBox(height: 7),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Text((points % 2500).toString() + ' / 2500 XP', style: const TextStyle(color: Color(0xFFD8C9E8), fontSize: 10)),
        ),
      ]),
    );
  }

  Widget _shortcut(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: purple.withValues(alpha: .28)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [purple.withValues(alpha: .28), purple.withValues(alpha: .08)]),
              border: Border.all(color: gold.withValues(alpha: .22)),
            ),
            child: Icon(icon, color: gold, size: 21),
          ),
          const SizedBox(height: 8),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 8)),
        ]),
      ),
    ),
  );

  Widget _adminTile(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(17),
    child: InkWell(
      onTap: onAdmin,
      borderRadius: BorderRadius.circular(17),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: purple.withValues(alpha: .16), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.admin_panel_settings_rounded, color: gold),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('لوحة الإدارة', 'Admin panel'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
            const SizedBox(height: 3),
            Text(tr('إدارة الأعضاء والبلاغات والرومات', 'Manage members, reports and rooms'), style: const TextStyle(color: muted, fontSize: 10)),
          ])),
          const Icon(Icons.chevron_right_rounded, color: gold),
        ]),
      ),
    ),
  );

  Future<void> _copyInvite(BuildContext context, String code) async {
    final invite = code.isEmpty ? 'ALFREDO' : 'ALFREDO-' + code;
    await Clipboard.setData(ClipboardData(text: invite));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم نسخ رمز الدعوة: ', 'Invite code copied: ') + invite)));
    }
  }

  Future<void> _openFollows(BuildContext context, bool showFollowers) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FollowListsScreen(english: english, initialFollowers: showFollowers)),
    );
  }
}
