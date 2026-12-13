import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "../../../../lib/require-admin";

export async function GET() {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  const { data, error } = await access.adminClient.from("profiles")
    .select("id,display_name,gender,birth_date,bio,city,country_code,is_verified,is_suspended,onboarding_complete,created_at,name_last_changed_at,location_updated_at")
    .order("created_at", { ascending: false }).limit(500);
  if (error) return NextResponse.json({ error: "Could not load members." }, { status: 500 });
  return NextResponse.json({ members: data });
}

export async function PATCH(request: NextRequest) {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  let body: { userId?: string; action?: string; reason?: string };
  try { body = await request.json(); } catch { return NextResponse.json({ error: "Invalid request." }, { status: 400 }); }
  if (!body.userId || !body.action || !body.reason?.trim()) {
    return NextResponse.json({ error: "Member ID, action and reason are required." }, { status: 400 });
  }
  const { data, error } = await access.adminClient.rpc("admin_update_member", {
    p_user_id: body.userId, p_action: body.action, p_reason: body.reason.trim().slice(0, 500),
  });
  if (error) {
    const status = error.code === "42501" ? 403 : error.code === "P0002" ? 404 : 400;
    return NextResponse.json({ error: error.message || "Could not update member." }, { status });
  }
  return NextResponse.json({ member: data });
}
