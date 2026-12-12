import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });

  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authorization = request.headers.get("Authorization");
  if (!authorization || !url || !anonKey || !serviceKey) {
    return Response.json({ error: "Unauthorized" }, { status: 401, headers: corsHeaders });
  }

  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authorization } } });
  const { data: { user }, error: authError } = await userClient.auth.getUser();
  if (authError || !user) return Response.json({ error: "Unauthorized" }, { status: 401, headers: corsHeaders });

  let body: { targetUserId?: string };
  try { body = await request.json(); } catch {
    return Response.json({ error: "Invalid request" }, { status: 400, headers: corsHeaders });
  }
  if (!body.targetUserId || body.targetUserId === user.id) {
    return Response.json({ error: "Invalid profile" }, { status: 400, headers: corsHeaders });
  }

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const [{ data: viewer, error: viewerError }, { data: target, error: targetError }] = await Promise.all([
    admin.from("profiles").select("latitude,longitude,onboarding_complete,is_suspended").eq("id", user.id).maybeSingle(),
    admin.from("profiles").select("id,latitude,longitude,onboarding_complete,is_suspended").eq("id", body.targetUserId).maybeSingle(),
  ]);
  if (viewerError || targetError) return Response.json({ error: "Profile lookup failed" }, { status: 503, headers: corsHeaders });
  if (!viewer?.onboarding_complete || viewer.is_suspended || !target?.onboarding_complete || target.is_suspended ||
      viewer.latitude == null || viewer.longitude == null || target.latitude == null || target.longitude == null) {
    return Response.json({ error: "Profile unavailable" }, { status: 404, headers: corsHeaders });
  }

  const [{ data: blockForward, error: blockForwardError }, { data: blockReverse, error: blockReverseError },
    { data: alreadyLiked, error: likeError }, { data: ownApprovedPhoto, error: ownPhotoError }] = await Promise.all([
    admin.from("blocks").select("blocker_id").eq("blocker_id", user.id).eq("blocked_id", target.id).maybeSingle(),
    admin.from("blocks").select("blocker_id").eq("blocker_id", target.id).eq("blocked_id", user.id).maybeSingle(),
    admin.from("likes").select("id").eq("actor_id", user.id).eq("target_id", target.id).maybeSingle(),
    admin.from("profile_photos").select("id").eq("user_id", user.id).eq("moderation_status", "approved").limit(1).maybeSingle(),
  ]);
  if (blockForwardError || blockReverseError || likeError || ownPhotoError) return Response.json({ error: "Profile access check failed" }, { status: 503, headers: corsHeaders });
  const blocked = Boolean(blockForward || blockReverse);
  const lat1 = viewer.latitude * Math.PI / 180;
  const lat2 = target.latitude * Math.PI / 180;
  const dLat = lat2 - lat1;
  const dLon = (target.longitude - viewer.longitude) * Math.PI / 180;
  const a = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) ** 2;
  const distanceKm = 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  if (blocked || alreadyLiked || !ownApprovedPhoto || distanceKm > 100) {
    return Response.json({ error: "Profile unavailable" }, { status: 404, headers: corsHeaders });
  }

  const { data: photo, error: photoError } = await admin.from("profile_photos").select("storage_path")
    .eq("user_id", target.id).eq("moderation_status", "approved")
    .order("position", { ascending: true }).limit(1).maybeSingle();
  if (photoError) return Response.json({ error: "Photo lookup failed" }, { status: 503, headers: corsHeaders });
  if (!photo) return Response.json({ error: "Photo not approved" }, { status: 404, headers: corsHeaders });

  const { data: signed, error } = await admin.storage.from("beeloved-profile-media")
    .createSignedUrl(photo.storage_path, 60);
  if (error || !signed?.signedUrl) {
    return Response.json({ error: "Photo unavailable" }, { status: 404, headers: corsHeaders });
  }
  return Response.json({ signedUrl: signed.signedUrl, expiresIn: 60 }, { headers: corsHeaders });
});
