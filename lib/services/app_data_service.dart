import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppDataService {
  AppDataService._();
  static final AppDataService instance = AppDataService._();
  SupabaseClient get _db => Supabase.instance.client;
  String get userId => _db.auth.currentUser!.id;

  Future<List<Map<String, dynamic>>> fetchRooms() async {
    final recentRows = await _db
        .from('room_visit_history')
        .select('room_id')
        .eq('user_id', userId)
        .order('last_visited_at', ascending: false)
        .limit(30);
    final recentRoomIds = recentRows.map((row) => row['room_id'].toString()).toSet().toList();
    final roomFilter = recentRoomIds.isEmpty
        ? 'status.eq.open,owner_id.eq.$userId,is_support_room.eq.true'
        : 'status.eq.open,owner_id.eq.$userId,is_support_room.eq.true,id.in.(${recentRoomIds.join(',')})';
    final rows = await _db.from('rooms').select('id,room_code,owner_id,name,description,category,mic_count,status,is_public,is_support_room,background_key,cover_url,is_locked,mic_locked,welcome_message,announcement,entrance_effect,mic_frame,created_at').or(roomFilter).order('created_at', ascending: false);
    final rooms = List<Map<String, dynamic>>.from(rows);
    if (rooms.isEmpty) return rooms;
    final ids = rooms.map((r) => r['id'] as String).toList();
    final members = await _db.from('room_members').select('room_id,user_id,member_role,staff_role,seat_number,is_muted,admin_muted,can_chat,joined_at').inFilter('room_id', ids);
    final userIds = <String>{...rooms.map((r) => r['owner_id'] as String), ...members.map((m) => m['user_id'] as String)}.toList();
    final people = await _db.from('member_directory').select('user_id,display_name,avatar_url,user_code,support_level,country_iso,bio').inFilter('user_id', userIds);
    final supportAssistantIds = <String>{};
    try {
      final assistants = await _db.from('support_assistants').select('user_id').eq('is_active', true);
      supportAssistantIds.addAll(assistants.map((row) => row['user_id'].toString()));
    } catch (_) {
      // Support badges remain hidden if the optional support directory is unavailable.
    }
    final byId = <String, Map<String, dynamic>>{
      for (final p in people)
        p['user_id'] as String: {
          ...Map<String, dynamic>.from(p),
          'is_support_assistant': supportAssistantIds.contains(p['user_id'].toString()),
        },
    };
    final profileRows = await _db.from('profiles').select('id,vip_level,profile_frame').inFilter('id', userIds);
    for (final p in profileRows) {
      final id = p['id'] as String;
      byId[id] = {
        ...?byId[id],
        'vip_level': p['vip_level'] ?? 1,
        'profile_frame': p['profile_frame'] ?? 'default',
      };
    }
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final member in members) {
      final id = member['room_id'] as String;
      grouped.putIfAbsent(id, () => []).add({...member, 'profile': byId[member['user_id']]});
    }
    final activityByRoom = <String, int>{};
    try {
      final activityRows = await _db
          .from('room_messages')
          .select('room_id')
          .inFilter('room_id', ids)
          .gte('created_at', DateTime.now().toUtc().subtract(const Duration(hours: 24)).toIso8601String());
      for (final row in activityRows) {
        final roomId = row['room_id']?.toString();
        if (roomId != null) activityByRoom[roomId] = (activityByRoom[roomId] ?? 0) + 1;
      }
    } catch (_) {
      // Room discovery remains available if recent-message activity is unavailable.
    }
    for (final room in rooms) {
      room['owner'] = byId[room['owner_id']];
      room['members'] = grouped[room['id']] ?? <Map<String, dynamic>>[];
      room['member_count'] = (room['members'] as List).length;
      room['activity_message_count'] = activityByRoom[room['id']?.toString()] ?? 0;
      room['interaction_score'] = ((room['member_count'] as int) * 2) + (room['activity_message_count'] as int);
    }
    return rooms;
  }

  Future<void> recordRoomVisit(String roomId) async {
    await _db.rpc('record_room_visit', params: {'p_room_id': roomId});
  }

  Future<List<Map<String, dynamic>>> fetchRecentRoomVisits({int limit = 30}) async {
    final rows = await _db
        .from('room_visit_history')
        .select('room_id,last_visited_at,visit_count,room_name_snapshot,room_code_snapshot,cover_url_snapshot,category_snapshot,owner_id_snapshot')
        .eq('user_id', userId)
        .order('last_visited_at', ascending: false)
        .limit(limit);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>?> fetchMyRoom() async {
    final row = await _db.from('rooms').select().eq('owner_id', userId).maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> createRoom({required String name, required String description, required int micCount, String category = 'chat'}) async {
    const allowed = {'chat', 'music', 'games', 'social'};
    if (!allowed.contains(category)) throw ArgumentError('Invalid room category.');
    final profile = await _db.from('profiles').select('user_code').eq('id', userId).single();
    final accountCode = (profile['user_code'] ?? '').toString();
    if (accountCode.isEmpty) throw StateError('Account ID is missing.');
    await _db.from('rooms').insert({
      'owner_id': userId,
      'room_code': accountCode,
      'name': name.trim(),
      'description': description.trim(),
      'category': category,
      'mic_count': micCount,
    });
  }

  Future<void> updateRoomMicCount(String roomId, int count) async {
    if (count < 1 || count > 30) throw ArgumentError('Microphone count must be 1–30.');
    await _db.from('rooms').update({'mic_count': count}).eq('id', roomId).eq('owner_id', userId);
  }

  Future<void> updateRoomDetails(String roomId,{required String name,required String description,required int micCount,required bool isPublic,required String status,required String backgroundKey}) async {
    if(name.trim().length<2 || name.trim().length>50) throw ArgumentError('Room name must be 2–50 characters.');
    if(micCount<1 || micCount>30) throw ArgumentError('Microphone count must be 1–30.');
    await _db.from('rooms').update({'name':name.trim(),'description':description.trim(),'mic_count':micCount,'is_public':isPublic,'status':status,'background_key':backgroundKey,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',roomId).eq('owner_id',userId);
  }

  Future<void> updateRoomMember(String roomId,String memberId,{required String role,int? seatNumber}) async {
    await _db.from('room_members').update({'member_role':role,'seat_number':seatNumber}).eq('room_id',roomId).eq('user_id',memberId);
  }

  Future<void> removeRoomMember(String roomId,String memberId) async {
    await _db.from('room_members').delete().eq('room_id',roomId).eq('user_id',memberId);
  }

  Future<void> deleteRoom(String roomId) async {
    final agency = await _db
        .from('agencies')
        .select('id')
        .eq('owner_id', userId)
        .maybeSingle();
    if (agency != null) {
      throw Exception("لا يمكن حذف هذا الروم لأنه هوية الوكالة ورومها الأساسي. / This room cannot be deleted because it is the agency's identity and primary room.");
    }
    await _db.from('rooms').delete().eq('id', roomId).eq('owner_id', userId);
  }

  Future<void> joinRoom(String roomId, {String? accessCode}) async {
    await _db.rpc('join_room_with_code', params: {'p_room_id': roomId, 'p_access_code': accessCode});
  }

  Future<bool> isFollowingRoom(String roomId) async {
    final row = await _db.from('room_followers').select('room_id').eq('room_id', roomId).eq('user_id', userId).maybeSingle();
    return row != null;
  }

  Future<void> followRoom(String roomId, bool follow) async {
    if (follow) {
      await _db.from('room_followers').upsert({'room_id': roomId, 'user_id': userId});
    } else {
      await _db.from('room_followers').delete().eq('room_id', roomId).eq('user_id', userId);
    }
  }

  Future<int> roomFollowerCount(String roomId) async {
    final rows = await _db.from('room_followers').select('user_id').eq('room_id', roomId);
    return rows.length;
  }

  Stream<List<Map<String,dynamic>>> roomMessagesStream(String roomId) {
    return _db.from('room_messages').stream(primaryKey: ['id']).eq('room_id', roomId).order('created_at').map((rows) => List<Map<String,dynamic>>.from(rows));
  }

  Future<void> sendRoomMessage(String roomId, String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    await _db.from('room_messages').insert({'room_id':roomId,'sender_id':userId,'body':text});
  }

  Future<Map<String,dynamic>> fetchMyProgress() async {
    final result = await _db.rpc('get_my_progress');
    return Map<String,dynamic>.from(result as Map);
  }

  Future<void> updatePreferences({required String theme, required String language}) async {
    await _db.rpc('set_my_theme',params:{'p_theme':theme,'p_language':language});
  }

  Future<void> setRoomAccessCode(String roomId,String code) async {
    await _db.rpc('set_room_access_code',params:{'p_room_id':roomId,'p_code':code});
  }

  Future<void> setRoomMicMuted(String roomId,bool muted) async {
    await _db.rpc('set_my_room_mic_state',params:{'p_room_id':roomId,'p_muted':muted});
  }

  Future<void> clearRoomAccessCode(String roomId) async {
    await _db.rpc('clear_room_access_code',params:{'p_room_id':roomId});
  }

  Future<void> toggleRoomFavorite(String roomId,bool favorite) async {
    if(favorite){await _db.from('room_favorites').upsert({'room_id':roomId,'user_id':userId});}
    else{await _db.from('room_favorites').delete().eq('room_id',roomId).eq('user_id',userId);}
  }

  Future<void> updateRoomCover(String roomId,String localPath) async {
    final file=File(localPath);
    final path='$userId/$roomId-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _db.storage.from('room-covers').upload(path,file, fileOptions:const FileOptions(upsert:true));
    final url=_db.storage.from('room-covers').getPublicUrl(path);
    await _db.from('rooms').update({'cover_url':url}).eq('id',roomId).eq('owner_id',userId);
  }

  Future<void> leaveRoom(String roomId) async {
    await _db.from('room_members').delete().eq('room_id', roomId).eq('user_id', userId);
  }

  Future<List<Map<String, dynamic>>> fetchDirectory() async {
    final rows = await _db.from('member_directory').select('user_id,user_code,display_name,country_iso,bio,avatar_url,support_level,is_private').neq('user_id', userId).eq('is_private',false).order('display_name');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> fetchConversations() async {
    final memberships = await _db.from('conversation_members').select('conversation_id').eq('user_id', userId);
    final ids = memberships.map((m) => m['conversation_id'] as String).toList();
    if (ids.isEmpty) return [];
    final conversations = await _db.from('conversations').select('id,title,is_group,created_at').inFilter('id', ids).order('created_at', ascending: false);
    final members = await _db.from('conversation_members').select('conversation_id,user_id').inFilter('conversation_id', ids).neq('user_id', userId);
    final otherIds = members.map((m) => m['user_id'] as String).toSet().toList();
    final people = otherIds.isEmpty ? <Map<String,dynamic>>[] : List<Map<String,dynamic>>.from(await _db.from('member_directory').select('user_id,user_code,display_name,avatar_url').inFilter('user_id', otherIds));
    final byId = {for (final p in people) p['user_id'] as String: p};
    final messages = List<Map<String,dynamic>>.from(await _db.from('messages').select('conversation_id,body,sender_id,created_at').inFilter('conversation_id', ids).order('created_at', ascending: false).limit(300));
    final participantByConversation = <String,String>{};
    for (final m in members) { participantByConversation[m['conversation_id'] as String] = m['user_id'] as String; }
    final latestByConversation = <String,Map<String,dynamic>>{};
    for (final message in messages) {
      final id = message['conversation_id'] as String;
      latestByConversation.putIfAbsent(id, () => message);
    }
    final result = <Map<String,dynamic>>[];
    for (final conversation in conversations) {
      final id = conversation['id'] as String;
      final otherId = participantByConversation[id];
      result.add({...conversation, 'person': otherId == null ? null : byId[otherId], 'last_message': latestByConversation[id]});
    }
    result.sort((a,b) {
      final at = (a['last_message'] as Map?)?['created_at']?.toString() ?? a['created_at'].toString();
      final bt = (b['last_message'] as Map?)?['created_at']?.toString() ?? b['created_at'].toString();
      return bt.compareTo(at);
    });
    return result;
  }

  Future<String> getOrCreateDirectConversation(String otherUserId) async {
    final id = await _db.rpc('create_direct_conversation', params: {'p_other_user_id': otherUserId});
    return id as String;
  }

  Stream<List<Map<String, dynamic>>> messagesStream(String conversationId) {
    return _db.from('messages').stream(primaryKey: ['id']).eq('conversation_id', conversationId).order('created_at').map((rows) => List<Map<String, dynamic>>.from(rows));
  }

  Future<void> sendMessage(String conversationId, String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    await _db.from('messages').insert({'conversation_id': conversationId, 'sender_id': userId, 'body': text});
  }

  Future<List<Map<String, dynamic>>> fetchPosts() async {
    final followed = await _db.from('user_follows').select('followed_id').eq('follower_id', userId);
    final authorIds = <String>{userId, ...followed.map((r) => r['followed_id'] as String)}.toList();
    final rows = await _db.from('posts').select('id,author_id,body,media_url,background_key,is_pinned,created_at').eq('is_hidden', false).inFilter('author_id', authorIds).order('is_pinned', ascending: false).order('created_at', ascending: false).limit(60);
    final posts = List<Map<String, dynamic>>.from(rows);
    if (posts.isEmpty) return posts;
    final ids = posts.map((p) => p['author_id'] as String).toSet().toList();
    final people = await _db.from('member_directory').select('user_id,user_code,display_name,avatar_url').inFilter('user_id', ids);
    final byId = {for (final p in people) p['user_id'] as String: p};
    final postIds = posts.map((p) => p['id'] as String).toList();
    final likes = await _db.from('post_likes').select('post_id,user_id').inFilter('post_id', postIds);
    final likeCounts = <String, int>{};
    final likedByMe = <String>{};
    for (final like in likes) {
      final id = like['post_id'] as String;
      likeCounts[id] = (likeCounts[id] ?? 0) + 1;
      if (like['user_id'] == userId) likedByMe.add(id);
    }
    for (final post in posts) {
      post['author'] = byId[post['author_id']];
      post['likes_count'] = likeCounts[post['id']] ?? 0;
      post['liked_by_me'] = likedByMe.contains(post['id']);
    }
    return posts;
  }

  Future<void> createPost(String body, {String? mediaUrl, String backgroundKey = 'none'}) async {
    final text = body.trim();
    if (text.isEmpty && (mediaUrl == null || mediaUrl.isEmpty)) return;
    const allowedBackgrounds = {'none', 'gold_post', 'purple_post'};
    if (!allowedBackgrounds.contains(backgroundKey)) throw ArgumentError('Invalid post background.');
    await _db.from('posts').insert({
      'author_id': userId,
      'body': text,
      'media_url': mediaUrl,
      'background_key': backgroundKey,
    });
  }

  Future<void> togglePostLike(String postId, bool currentlyLiked) async {
    if (currentlyLiked) {
      await _db.from('post_likes').delete().eq('post_id', postId).eq('user_id', userId);
    } else {
      await _db.from('post_likes').insert({'post_id': postId, 'user_id': userId});
    }
  }

  Future<bool> isFollowingMember(String memberId) async {
    final row = await _db.from('user_follows').select('follower_id').eq('follower_id', userId).eq('followed_id', memberId).maybeSingle();
    return row != null;
  }

  Future<void> followMember(String memberId, bool follow) async {
    if (follow) {
      await _db.from('user_follows').insert({'follower_id': userId, 'followed_id': memberId});
    } else {
      await _db.from('user_follows').delete().eq('follower_id', userId).eq('followed_id', memberId);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCommunityBanners() async {
    final rows = await _db.from('community_banners')
      .select('id,creator_id,banner_type,title,caption,image_url,event_at,venue,status,created_at')
      .eq('status', 'published')
      .order('created_at', ascending: false)
      .limit(40);
    final banners = List<Map<String, dynamic>>.from(rows);
    if (banners.isEmpty) return banners;
    final ids = banners.map((b) => b['creator_id'] as String).toSet().toList();
    final people = await _db.from('member_directory')
      .select('user_id,display_name,user_code,avatar_url,support_level')
      .inFilter('user_id', ids);
    final byId = {for (final p in people) p['user_id'] as String: p};
    for (final banner in banners) { banner['creator'] = byId[banner['creator_id']]; }
    return banners;
  }

  Future<void> createCommunityBanner({
    required String title,
    required String caption,
    required String imageUrl,
    required DateTime eventAt,
    required String venue,
  }) async {
    await _db.from('community_banners').insert({
      'creator_id': userId,
      'banner_type': 'member_event',
      'title': title.trim(),
      'caption': caption.trim(),
      'image_url': imageUrl,
      'event_at': eventAt.toUtc().toIso8601String(),
      'venue': venue.trim(),
      'status': 'published',
    });
  }

  Future<List<Map<String, dynamic>>> fetchIncomingMessageRequests() async {
    final rows = await _db.from('message_requests')
      .select('id,sender_id,recipient_id,message,status,created_at')
      .eq('recipient_id', userId)
      .eq('status', 'pending')
      .order('created_at', ascending: false);
    final requests = List<Map<String, dynamic>>.from(rows);
    if (requests.isEmpty) return requests;
    final ids = requests.map((r) => r['sender_id'] as String).toSet().toList();
    final people = await _db.from('member_directory')
      .select('user_id,display_name,user_code,avatar_url,support_level')
      .inFilter('user_id', ids);
    final byId = {for (final p in people) p['user_id'] as String: p};
    for (final request in requests) { request['sender'] = byId[request['sender_id']]; }
    return requests;
  }

  Future<String> sendMessageRequest(String recipientId, {String message = ''}) async {
    final id = await _db.rpc('send_message_request', params: {
      'p_recipient_id': recipientId,
      'p_message': message,
    });
    return id.toString();
  }

  Future<String?> respondMessageRequest(String requestId, {required bool accept}) async {
    final result = await _db.rpc('respond_message_request', params: {
      'p_request_id': requestId,
      'p_accept': accept,
    });
    return result?.toString();
  }

  Future<void> blockMember(String memberId) async {
    await _db.from('user_blocks').insert({'blocker_id': userId, 'blocked_id': memberId});
  }

  Future<void> unblockMember(String memberId) async {
    await _db.from('user_blocks').delete().eq('blocker_id', userId).eq('blocked_id', memberId);
  }

  Future<List<Map<String, dynamic>>> fetchPostComments(String postId) async {
    final rows = await _db.from('post_comments')
      .select('id,post_id,author_id,body,created_at')
      .eq('post_id', postId)
      .eq('is_hidden', false)
      .order('created_at', ascending: true)
      .limit(100);
    final comments = List<Map<String, dynamic>>.from(rows);
    if (comments.isEmpty) return comments;
    final ids = comments.map((c) => c['author_id'] as String).toSet().toList();
    final people = await _db.from('member_directory')
      .select('user_id,display_name,user_code,avatar_url')
      .inFilter('user_id', ids);
    final byId = {for (final p in people) p['user_id'] as String: p};
    for (final comment in comments) { comment['author'] = byId[comment['author_id']]; }
    return comments;
  }

  Future<void> addPostComment(String postId, String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    await _db.from('post_comments').insert({
      'post_id': postId,
      'author_id': userId,
      'body': text,
    });
  }

  Future<void> setPostPinned(String postId, bool pinned) async {
    await _db.rpc('set_post_pinned', params: {
      'p_post_id': postId,
      'p_pinned': pinned,
    });
  }


  Future<List<Map<String, dynamic>>> fetchFollowMembers({required bool followers}) async {
    final rows = followers
      ? await _db.from('user_follows').select('follower_id').eq('followed_id', userId).order('created_at', ascending: false)
      : await _db.from('user_follows').select('followed_id').eq('follower_id', userId).order('created_at', ascending: false);
    final ids = rows.map((r) => (followers ? r['follower_id'] : r['followed_id']) as String).toList();
    if (ids.isEmpty) return [];
    final people = await _db.from('member_directory')
      .select('user_id,user_code,display_name,avatar_url,support_level')
      .inFilter('user_id', ids);
    final byId = {for (final p in people) p['user_id'] as String: p};
    return ids.where(byId.containsKey).map((id) => Map<String,dynamic>.from(byId[id]!)).toList();
  }

}
