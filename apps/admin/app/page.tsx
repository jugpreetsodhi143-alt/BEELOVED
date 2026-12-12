"use client";

import { useEffect, useMemo, useState } from "react";
import { createBrowserClient } from "@supabase/ssr";

type AdminRole = { role: "owner" | "moderator" | "support" };

export default function Home() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
  const anon = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY ?? "";
  const client = useMemo(() => url && anon ? createBrowserClient(url, anon) : null, [url, anon]);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [role, setRole] = useState<AdminRole | null>(null);
  const [sessionReady, setSessionReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");

  async function verifyAdmin() {
    if (!client) return;
    const { data: { user } } = await client.auth.getUser();
    if (!user) { setRole(null); setSessionReady(true); return; }
    const { data, error } = await client.from("admin_roles").select("role").eq("user_id", user.id).maybeSingle();
    setRole(!error && data ? data as AdminRole : null);
    setSessionReady(true);
  }

  useEffect(() => { void verifyAdmin(); }, [client]);

  async function signIn(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!client) return;
    setBusy(true); setMessage("");
    const { error } = await client.auth.signInWithPassword({ email: email.trim(), password });
    if (error) setMessage(error.message);
    else await verifyAdmin();
    setBusy(false);
  }

  async function signOut() {
    await client?.auth.signOut();
    setRole(null);
    setMessage("Signed out.");
  }

  return (
    <main style={{ maxWidth: 760, margin: "64px auto", padding: 24, fontFamily: "Arial, sans-serif", color: "#30202a" }}>
      <p style={{ color: "#9d426c", fontWeight: 800, letterSpacing: 4 }}>BEELOVED</p>
      <h1 style={{ fontSize: 34 }}>Private Admin Console</h1>
      {!client ? <section style={panel}><h2>Configuration required</h2><p>Set the separate BEELOVED NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_ANON_KEY environment variables. Never use a service-role key in this app.</p></section>
      : !sessionReady ? <p>Checking secure session…</p>
      : role ? <section style={panel}>
          <h2>Admin access verified</h2>
          <p>Signed-in role: <strong>{role.role}</strong></p>
          <p>This account has an explicit row in the BEELOVED admin_roles table. No public signup or self-service role assignment is provided.</p>
          <h3>Operations modules</h3>
          <ul><li>Member and verification review — pending implementation</li><li>Reports and moderation queue — pending implementation</li><li>Audit log viewer — pending implementation</li><li>Backup and restore status — pending implementation</li></ul>
          <p>Administrative data actions must be implemented through separately authorized server-side endpoints before this console is used operationally.</p>
          <button onClick={signOut} style={button}>Sign out</button>
        </section>
      : <section style={panel}>
          <h2>Administrator sign in</h2>
          <p>Only accounts provisioned by the project owner can enter. Ordinary member accounts are denied.</p>
          <form onSubmit={signIn}>
            <label style={label}>Email</label>
            <input value={email} onChange={e => setEmail(e.target.value)} type="email" autoComplete="username" required style={input}/>
            <label style={label}>Password</label>
            <input value={password} onChange={e => setPassword(e.target.value)} type="password" autoComplete="current-password" required style={input}/>
            <button disabled={busy} type="submit" style={button}>{busy ? "Checking…" : "Sign in"}</button>
          </form>
          {message && <p role="alert">{message}</p>}
        </section>}
      <p style={{ fontSize: 12, color: "#74636c", marginTop: 28 }}>BEELOVED admin is independent from SOLIN GREEN. Keep deployment access restricted and use HTTPS.</p>
    </main>
  );
}

const panel: React.CSSProperties = { background: "white", border: "1px solid #eadde3", borderRadius: 18, padding: 24, marginTop: 24 };
const label: React.CSSProperties = { display: "block", marginTop: 14, marginBottom: 6, fontWeight: 700 };
const input: React.CSSProperties = { boxSizing: "border-box", width: "100%", padding: 12, border: "1px solid #d8cbd1", borderRadius: 8 };
const button: React.CSSProperties = { marginTop: 18, padding: "12px 18px", border: 0, borderRadius: 9, background: "#8b315b", color: "white", fontWeight: 700, cursor: "pointer" };
