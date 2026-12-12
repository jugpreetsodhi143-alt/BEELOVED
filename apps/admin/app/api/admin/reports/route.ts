import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "../../../../lib/require-admin";

export async function GET() {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  const { data, error } = await access.adminClient.from("reports")
    .select("id,reporter_id,reported_user_id,reason,details,status,created_at")
    .order("created_at", { ascending: false }).limit(100);
  if (error) return NextResponse.json({ error: "Could not load reports." }, { status: 500 });
  return NextResponse.json({ reports: data });
}

export async function PATCH(request: NextRequest) {
  const access = await requireAdmin();
  if ("response" in access) return access.response;
  if (access.role !== "owner" && access.role !== "moderator") {
    return NextResponse.json({ error: "Moderator permission required." }, { status: 403 });
  }
  let body: { id?: string; status?: string };
  try { body = await request.json(); } catch { return NextResponse.json({ error: "Invalid request." }, { status: 400 }); }
  const allowed = ["reviewing", "resolved", "dismissed"];
  if (!body.id || !allowed.includes(body.status ?? "")) {
    return NextResponse.json({ error: "A report ID and valid status are required." }, { status: 400 });
  }
  const { data, error } = await access.adminClient.from("reports")
    .update({ status: body.status }).eq("id", body.id)
    .select("id,reported_user_id,status").maybeSingle();
  if (error || !data) return NextResponse.json({ error: "Could not update report." }, { status: 500 });
  const { error: auditError } = await access.adminClient.from("admin_audit_logs").insert({
    actor_id: access.user.id, action: "report_status_changed",
    target_user_id: data.reported_user_id, details: { report_id: data.id, status: data.status },
  });
  if (auditError) return NextResponse.json({ error: "Report updated, but audit logging failed. Stop and investigate before further moderation." }, { status: 500 });
  return NextResponse.json({ report: data });
}
