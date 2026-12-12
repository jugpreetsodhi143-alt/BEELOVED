import "server-only";
import { cookies } from "next/headers";
import { NextResponse } from "next/server";
import { createServerClient } from "@supabase/ssr";
import { createClient } from "@supabase/supabase-js";

export async function requireAdmin() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const anonKey = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !anonKey || !serviceKey) {
    return { response: NextResponse.json({ error: "Admin server is not configured." }, { status: 503 }) } as const;
  }

  const cookieStore = await cookies();
  const sessionClient = createServerClient(url, anonKey, {
    cookies: {
      getAll() { return cookieStore.getAll(); },
      setAll(values: { name: string; value: string; options?: Parameters<typeof cookieStore.set>[2] }[]) {
        try { values.forEach(({ name, value, options }) => cookieStore.set(name, value, options)); }
        catch { /* Server components may not permit cookie writes; API routes can. */ }
      },
    },
  });

  const { data: { user }, error } = await sessionClient.auth.getUser();
  if (error || !user) {
    return { response: NextResponse.json({ error: "Authentication required." }, { status: 401 }) } as const;
  }

  const { data: role, error: roleError } = await sessionClient
    .from("admin_roles").select("role").eq("user_id", user.id).maybeSingle();
  if (roleError || !role) {
    return { response: NextResponse.json({ error: "Administrator access required." }, { status: 403 }) } as const;
  }

  const adminClient = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  return { user, role: role.role as "owner" | "moderator" | "support", adminClient } as const;
}
