import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { AccessToken } from "npm:livekit-server-sdk@2.20.2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });
  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization) return Response.json({ error: "Authentication required" }, { status: 401, headers: cors });
    const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (authError || !authData.user) return Response.json({ error: "Invalid session" }, { status: 401, headers: cors });
    const livekitUrl = Deno.env.get("LIVEKIT_URL");
    const apiKey = Deno.env.get("LIVEKIT_API_KEY");
    const apiSecret = Deno.env.get("LIVEKIT_API_SECRET");
    if (!livekitUrl || !apiKey || !apiSecret) {
      return Response.json({ error: "Live audio service is not configured on the server" }, { status: 503, headers: cors });
    }
    const body = await req.json();
    const roomId = String(body.room_id ?? "");
    if (!roomId) return Response.json({ error: "room_id is required" }, { status: 400, headers: cors });
    const { data: room, error: roomError } = await supabase.from("rooms")
      .select("id,owner_id,status,mic_locked").eq("id", roomId).maybeSingle();
    if (roomError || !room || room.status !== "open") {
      return Response.json({ error: "Room not found or closed" }, { status: 404, headers: cors });
    }
    const { data: membership, error: membershipError } = await supabase.from("room_members")
      .select("staff_role,seat_number,admin_muted").eq("room_id", roomId)
      .eq("user_id", authData.user.id).maybeSingle();
    if (membershipError) return Response.json({ error: "Unable to verify room membership" }, { status: 403, headers: cors });
    const isOwner = room.owner_id === authData.user.id;
    const hasSeat = membership?.seat_number != null;
    const isAdminMuted = membership?.admin_muted === true;
    const isStaff = ["assistant", "moderator"].includes(String(membership?.staff_role ?? "member"));
    const micLockedForMember = room.mic_locked === true && !isOwner && !isStaff;
    const canPublish = !isAdminMuted && !micLockedForMember && (isOwner || hasSeat);
    const accessToken = new AccessToken(apiKey, apiSecret, { identity: authData.user.id, ttl: "1h" });
    accessToken.addGrant({ roomJoin: true, room: "alfredo_" + room.id, canPublish, canSubscribe: true });
    return Response.json({
      server_url: livekitUrl, token: await accessToken.toJwt(), can_publish: canPublish,
      admin_muted: isAdminMuted, mic_locked: room.mic_locked === true,
    }, { headers: cors });
  } catch (error) {
    console.error("livekit-token:", error);
    return Response.json({ error: "Unable to create voice session" }, { status: 500, headers: cors });
  }
});
