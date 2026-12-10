import 'package:livekit_client/livekit_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class VoiceAudioService {
  VoiceAudioService._();
  static final VoiceAudioService instance = VoiceAudioService._();
  Room? _room;
  Room? get room => _room;

  Future<void> connect(String roomId, {bool enableMicrophone = false}) async {
    await disconnect();
    final response = await Supabase.instance.client.functions.invoke(
      'livekit-token',
      body: {'room_id': roomId},
    );
    if (response.status < 200 || response.status >= 300) {
      final payload = response.data;
      throw Exception(payload is Map ? payload['error'] ?? 'Voice service unavailable' : 'Voice service unavailable');
    }
    final data = Map<String, dynamic>.from(response.data as Map);
    final serverUrl = data['server_url'] as String;
    final token = data['token'] as String;
    final room = Room();
    try {
      await room.connect(
        serverUrl,
        token,
        roomOptions: RoomOptions(adaptiveStream: true, dynacast: true),
      );
      _room = room;
      final localParticipant = room.localParticipant;
      if (enableMicrophone && localParticipant != null) {
        await localParticipant.setMicrophoneEnabled(true);
      }
    } catch (_) {
      await room.dispose();
      rethrow;
    }
  }

  Future<void> setMicrophoneEnabled(bool enabled) async {
    final room = _room;
    if (room == null) throw StateError('Not connected to a voice room.');
    final localParticipant = room.localParticipant;
    if (localParticipant == null) throw StateError('Voice participant is not ready.');
    await localParticipant.setMicrophoneEnabled(enabled);
  }

  Future<void> disconnect() async {
    final room = _room;
    _room = null;
    if (room != null) {
      try { await room.disconnect(); } finally { await room.dispose(); }
    }
  }
}
