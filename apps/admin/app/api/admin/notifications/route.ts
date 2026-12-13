import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "../../../../lib/require-admin";

export async function POST(request: NextRequest) {
  const access = await requireAdmin();
  if ("response" in access) return access.response;

  let body: { userId?: string; title?: string; body?: string };
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Invalid request." }, { status: 400 });
  }

  const userId = body.userId?.trim();
  const title = body.title?.trim();
  const message = body.body?.trim();
  if (!userId || !title || !message || title.length > 120 || message.length > 2000) {
    return NextResponse.json(
      { error: "A member, title (1–120 characters) and message (1–2000 characters) are required." },
      { status: 400 },
    );
  }

  if (!["owner", "moderator", "support"].includes(access.role)) {
    return NextResponse.json(
      { error: "Your administrator role cannot send member notifications." },
      { status: 403 },
    );
  }

  const { data: member, error: memberError } = await access.adminClient
    .from("profiles")
    .select("id")
    .eq("id", userId)
    .maybeSingle();

  if (memberError || !member) {
    return NextResponse.json({ error: "Member not found." }, { status: 404 });
  }

  // Do not request the inserted row back here: the table's SELECT policy
  // intentionally allows members to read only their own notifications.
  // The admin INSERT is separately authorized by the database policy.
  const { error } = await access.adminClient.from("member_notifications").insert({
    user_id: userId,
    title,
    body: message,
    created_by: access.user.id,
  });

  if (error) {
    return NextResponse.json(
      { error: "Could not send notification. Check notification table setup and administrator permissions." },
      { status: 500 },
    );
  }

  return NextResponse.json({ success: true }, { status: 201 });
}
