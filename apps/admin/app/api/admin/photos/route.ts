import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "../../../../lib/require-admin";

export async function GET() {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  const { data, error } = await access.adminClient.from("profile_photos")
    .select("id,user_id,storage_path,position,created_at")
    .eq("moderation_status", "pending").order("created_at", { ascending: true }).limit(100);
  if (error) return NextResponse.json({ error: "Could not load pending photos." }, { status: 500 });

  const photos = await Promise.all((data ?? []).map(async (photo) => {
    const [{ data: signed }, { data: profile }] = await Promise.all([
      access.adminClient.storage.from("beeloved-profile-media").createSignedUrl(photo.storage_path, 120),
      access.adminClient.from("profiles").select("display_name").eq("id", photo.user_id).maybeSingle(),
    ]);
    return { id: photo.id, user_id: photo.user_id, position: photo.position,
      created_at: photo.created_at, display_name: profile?.display_name ?? "Member",
      signed_url: signed?.signedUrl ?? null };
  }));
  return NextResponse.json({ photos });
}

export async function PATCH(request: NextRequest) {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  let body: { id?: string; status?: string; reason?: string };
  try { body = await request.json(); } catch { return NextResponse.json({ error: "Invalid request." }, { status: 400 }); }
  if (!body.id || !body.status || !body.reason?.trim()) {
    return NextResponse.json({ error: "Photo ID, decision and reason are required." }, { status: 400 });
  }
  const { data, error } = await access.adminClient.rpc("admin_moderate_photo", {
    p_photo_id: body.id, p_status: body.status, p_reason: body.reason.trim().slice(0, 500),
  });
  if (error) {
    const status = error.code === "42501" ? 403 : error.code === "P0002" ? 404 : 400;
    return NextResponse.json({ error: error.message || "Could not moderate photo." }, { status });
  }
  return NextResponse.json({ photo: data });
}
