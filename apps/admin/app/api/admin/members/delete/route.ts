import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@supabase/supabase-js";
import { requireAdmin } from "../../../../../lib/require-admin";

export async function DELETE(request: NextRequest) {
  const access = await requireAdmin();
  if ("response" in access) return access.response;

  // Permanent account deletion is restricted to the primary owner.
  if (access.role !== "owner") {
    return NextResponse.json({ error: "Only the BEELOVED owner can permanently delete member accounts." }, { status: 403 });
  }

  let body: { userId?: string; confirmation?: string };
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Invalid request." }, { status: 400 });
  }

  const userId = body.userId?.trim();
  if (!userId || body.confirmation !== "DELETE") {
    return NextResponse.json({ error: "Member ID and the exact confirmation DELETE are required." }, { status: 400 });
  }
  if (userId === access.user.id) {
    return NextResponse.json({ error: "You cannot delete your own administrator account from this screen." }, { status: 400 });
  }

  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceRoleKey) {
    return NextResponse.json({ error: "Permanent deletion is not configured. Add SUPABASE_SERVICE_ROLE_KEY as a server-only Vercel environment variable." }, { status: 503 });
  }

  const { data: member, error: memberError } = await access.adminClient
    .from("profiles").select("id").eq("id", userId).maybeSingle();
  if (memberError || !member) {
    return NextResponse.json({ error: "Member not found." }, { status: 404 });
  }

  const privilegedClient = createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { error } = await privilegedClient.auth.admin.deleteUser(userId, false);
  if (error) {
    return NextResponse.json({ error: "Account deletion failed. Related database records may be preventing deletion; no success was reported." }, { status: 500 });
  }

  return NextResponse.json({ success: true, deletedUserId: userId }, { status: 200 });
}
