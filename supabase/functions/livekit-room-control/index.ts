import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { RoomServiceClient } from "npm:livekit-server-sdk@2.20.2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function livekitHost(value: string) {
  return value.replace(/^wss:/, "https:").replace(/^ws:/, "http:");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });
  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization) return Response.json({ error: "Authentication required" }, { status: 401, headers: cors });
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const livekitUrl = Deno.env.get("LIVEKIT_URL");
    const livekitKey = Deno.env.get("LIVEKIT_API_KEY");
    const livekitSecret = Deno.env.get("LIVEKIT_API_SECRET");
    if (!serviceKey || !livekitUrl || !livekitKey || !livekitSecret) {
      return Response.json({ error: "Room moderation service is not configured" }, { status: 503, headers: cors });
    }
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser();
    if (authError || !authData.user) return Response.json({ error: "Invalid session" }, { status: 401, headers: cors });
    const body = await req.json();
    const roomId = String(body.room_id ?? "");
    const action = String(body.action ?? "");
    const targetUserId = String(body.user_id ?? "");
    const allowed = ["mute", "unmute", "remove_mic", "kick", "assign_mic", "mic_lock", "mic_unlock", "sync_permissions"];
    if (!roomId || !allowed.includes(action)) return Response.json({ error: "Invalid moderation request" }, { status: 400, headers: cors });
    if (action === "sync_permissions") {
      const { data: roomAccess, error: roomAccessError } = await userClient
        .from("rooms").select("id,owner_id").eq("id", roomId).maybeSingle();
      if (roomAccessError || !roomAccess) {
        return Response.json({ error: "Room access required" }, { status: 403, headers: cors });
      }
      if (roomAccess.owner_id !== authData.user.id) {
        const { data: membership, error: membershipError } = await userClient
          .from("room_members").select("user_id,staff_role")
          .eq("room_id", roomId).eq("user_id", authData.user.id).maybeSingle();
        if (membershipError || !membership || !["assistant", "moderator"].includes(String(membership.staff_role ?? "member"))) {
          return Response.json({ error: "Room staff permission required to sync permissions" }, { status: 403, headers: cors });
        }
      }
    } else if (action === "mic_lock" || action === "mic_unlock") {
      const { error } = await userClient.rpc("set_room_mic_lock_moderator_only", { p_room_id: roomId, p_locked: action === "mic_lock" });
      if (error) return Response.json({ error: error.message }, { status: 403, headers: cors });
    } else {
      if (!targetUserId) return Response.json({ error: "user_id is required" }, { status: 400, headers: cors });
      let error;
      if (action === "assign_mic") {
        const seat = Number(body.seat_number);
        if (!Number.isInteger(seat)) return Response.json({ error: "seat_number is required" }, { status: 400, headers: cors });
        ({ error } = await userClient.rpc("assign_room_seat", { p_room_id: roomId, p_user_id: targetUserId, p_seat_number: seat }));
      } else {
        const duration = body.duration_minutes == null ? null : Number(body.duration_minutes);
        ({ error } = await userClient.rpc("moderate_room_member", {
          p_room_id: roomId, p_user_id: targetUserId, p_action: action,
          p_duration_minutes: duration, p_reason: String(body.reason ?? "Room moderation"),
        }));
      }
      if (error) return Response.json({ error: error.message }, { status: 403, headers: cors });
    }
    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: room, error: roomError } = await admin.from("rooms").select("id,owner_id,mic_locked").eq("id", roomId).maybeSingle();
    if (roomError || !room) return Response.json({ ok: true, livekit_synced: false }, { headers: cors });
    const roomName = "alfredo_" + roomId;
    const roomService = new RoomServiceClient(livekitHost(livekitUrl), livekitKey, livekitSecret);
    if (action === "kick") {
      try { await roomService.removeParticipant(roomName, targetUserId); } catch (_) {}
      return Response.json({ ok: true, livekit_synced: true }, { headers: cors });
    }
    const { data: members } = await admin.from("room_members").select("user_id,staff_role,seat_number,admin_muted").eq("room_id", roomId);
    const memberById = new Map((members ?? []).map((m: any) => [m.user_id, m]));
    const participants = await roomService.listParticipants(roomName).catch(() => []);
    for (const participant of participants) {
      const member: any = memberById.get(participant.identity);
      const isOwner = room.owner_id === participant.identity;
      const staff = ["assistant", "moderator"].includes(String(member?.staff_role ?? "member"));
      const hasSeat = member?.seat_number != null;
      const adminMuted = member?.admin_muted === true;
      const canPublish = isOwner || (hasSeat && !adminMuted && (room.mic_locked !== true || staff));
      try { await roomService.updateParticipant(roomName, participant.identity, undefined, { canPublish, canSubscribe: true }); }
      catch (error) { console.error("participant permission sync:", participant.identity, error); }
    }
    return Response.json({ ok: true, livekit_synced: true }, { headers: cors });
  } catch (error) {
    console.error("livekit-room-control:", error);
    return Response.json({ error: "Unable to apply room moderation" }, { status: 500, headers: cors });
  }
});
