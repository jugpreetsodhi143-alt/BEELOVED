import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "../../../../lib/require-admin";

export async function GET() {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  const { data, error } = await access.adminClient.from("profiles")
    .select("id,display_name,city,is_verified,is_suspended,onboarding_complete,created_at")
    .order("created_at", { ascending: false }).limit(100);
  if (error) return NextResponse.json({ error: "Could not load members." }, { status: 500 });
  return NextResponse.json({ members: data });
}

export async function PATCH(request: NextRequest) {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  if (access.role !== "owner" && access.role !== "moderator") {
    return NextResponse.json({ error: "Moderator permission required." }, { status: 403 });
  }
  let body: { userId?: string; action?: string; reason?: string };
  try { body = await request.json(); } catch { return NextResponse.json({ error: "Invalid request." }, { status: 400 }); }
  if (!body.userId || !body.reason?.trim() || body.reason.trim().length > 500) {
    return NextResponse.json({ error: "A member ID and a reason (up to 500 characters) are required." }, { status: 400 });
  }
  if (body.action === "verify" || body.action === "unverify") {
    if (access.role !== "owner") return NextResponse.json({ error: "Only the owner can change verification status." }, { status: 403 });
  } else if (!["suspend", "unsuspend"].includes(body.action ?? "")) {
    return NextResponse.json({ error: "Unsupported member action." }, { status: 400 });
  }

  const changes = body.action === "verify" ? { is_verified: true }
    : body.action === "unverify" ? { is_verified: false }
    : body.action === "suspend" ? { is_suspended: true }
    : { is_suspended: false };

  const { data, error } = await access.adminClient.from("profiles").update(changes)
    .eq("id", body.userId).select("id,is_verified,is_suspended").maybeSingle();
  if (error || !data) return NextResponse.json({ error: "Could not update member." }, { status: 500 });

  const { error: auditError } = await access.adminClient.from("admin_audit_logs").insert({
    actor_id: access.user.id,
    action: `member_${body.action}`,
    target_user_id: data.id,
    details: { reason: body.reason.trim() },
  });
  if (auditError) return NextResponse.json({ error: "Member updated, but audit logging failed. Stop and investigate before further moderation." }, { status: 500 });
  return NextResponse.json({ member: data });
}
