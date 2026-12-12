"use client";

import { useEffect, useMemo, useState } from "react";
import { createBrowserClient } from "@supabase/ssr";

type AdminRole = { role: "owner" | "moderator" | "support" };
type Report = { id: string; reporter_id: string; reported_user_id: string; reason: string; details: string; status: string; created_at: string };
type Member = { id: string; display_name: string; city: string | null; is_verified: boolean; is_suspended: boolean; onboarding_complete: boolean };\ntype Photo = { id: string; user_id: string; position: number; display_name: string; signed_url: string | null };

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
  const [reports, setReports] = useState<Report[]>([]);\n  const [members, setMembers] = useState<Member[]>([]);\n  const [photos, setPhotos] = useState<Photo[]>([]);

  async function verifyAdmin() {
    if (!client) return;
    const { data: { user } } = await client.auth.getUser();
    if (!user) { setRole(null); setSessionReady(true); return; }
    const { data, error } = await client.from("admin_roles").select("role").eq("user_id", user.id).maybeSingle();
    if (!error && data) {
      setRole(data as AdminRole);
    } else {
      setRole(null);
      setMessage("This account is not provisioned as a BEELOVED administrator.");
      await client.auth.signOut();
    }
    setSessionReady(true);
  }

  useEffect(() => { void verifyAdmin(); }, [client]);

  async function loadReports() {
    const response = await fetch("/api/admin/reports", { cache: "no-store" });
    const payload = await response.json();
    if (!response.ok) { setMessage(payload.error ?? "Could not load moderation queue."); return; }
    setReports(payload.reports ?? []);
  }

  async function loadMembers() {
    const response = await fetch("/api/admin/members", { cache: "no-store" });
    const payload = await response.json();
    if (!response.ok) { setMessage(payload.error ?? "Could not load members."); return; }
    setMembers(payload.members ?? []);
  }

  async function loadPhotos() {
    const response = await fetch("/api/admin/photos", { cache: "no-store" });
    const payload = await response.json();
    if (!response.ok) { setMessage(payload.error ?? "Could not load photo queue."); return; }
    setPhotos(payload.photos ?? []);
  }

  useEffect(() => { if (role) { void loadReports(); void loadMembers(); void loadPhotos(); } }, [role]);

  async function signIn(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!client) return;
    setBusy(true); setMessage("");
    const { error } = await client.auth.signInWithPassword({ email: email.trim(), password });
    if (error) setMessage(error.message);
    else await verifyAdmin();
    setBusy(false);
  }

  async function updateReport(id: string, status: string) {
    setBusy(true); setMessage("");
    const response = await fetch("/api/admin/reports", {
      method: "PATCH", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ id, status }),
    });
    const payload = await response.json();
    if (!response.ok) setMessage(payload.error ?? "Could not update report.");
    else await loadReports();
    setBusy(false);
  }

  async function updateMember(userId: string, action: string) {\n    const reason = window.prompt("Enter the reason for this account action (required):");\n    if (!reason?.trim()) return;\n    setBusy(true); setMessage("");\n    const response = await fetch("/api/admin/members", { method: "PATCH", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ userId, action, reason }) });\n    const payload = await response.json();\n    if (!response.ok) setMessage(payload.error ?? "Could not update member.");\n    else await loadMembers();\n    setBusy(false);\n  }\n\n  async function moderatePhoto(id: string, status: string) {\n    const reason = window.prompt('Enter a moderation reason (required):');\n    if (!reason?.trim()) return;\n    setBusy(true); setMessage('');\n    const response = await fetch('/api/admin/photos', { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id, status, reason }) });\n    const payload = await response.json();\n    if (!response.ok) setMessage(payload.error ?? 'Could not moderate photo.');\n    else await loadPhotos();\n    setBusy(false);\n  }\n\n  async function signOut() {
    await client?.auth.signOut();
    setRole(null); setReports([]); setMembers([]); setPhotos([]); setMessage("Signed out.");
  }

  return (
    <main style={{ maxWidth: 900, margin: "52px auto", padding: 24, fontFamily: "Arial, sans-serif", color: "#30202a" }}>
      <p style={{ color: "#9d426c", fontWeight: 800, letterSpacing: 4 }}>BEELOVED</p>
      <h1 style={{ fontSize: 34 }}>Private Admin Console</h1>
      {!client ? <section style={panel}><h2>Configuration required</h2><p>Set the separate BEELOVED Supabase URL and public anon key. The service-role key must remain server-side only.</p></section>
      : !sessionReady ? <p>Checking secure session…</p>
      : role ? <section style={panel}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
            <div><h2 style={{ marginBottom: 4 }}>Moderation queue</h2><p style={{ marginTop: 0 }}>Verified admin role: <strong>{role.role}</strong></p></div>
            <button onClick={signOut} style={button}>Sign out</button>
          </div>
          <button onClick={() => { void loadReports(); void loadMembers(); void loadPhotos(); }} disabled={busy} style={secondaryButton}>Refresh data</button>
          <h2 style={{ marginTop: 28 }}>Member accounts</h2>
          {members.length === 0 ? <p>No member profiles found.</p> : members.map(member => (
            <article key={member.id} style={reportCard}>
              <div style={{ display: "flex", justifyContent: "space-between", gap: 12, flexWrap: "wrap" }}>
                <strong>{member.display_name}{member.city ? ` · ${member.city}` : ""}</strong>
                <span style={pill}>{member.is_suspended ? "Suspended" : member.is_verified ? "Verified" : "Unverified"}</span>
              </div>
              <small>{member.id}<br/>Profile complete: {member.onboarding_complete ? "Yes" : "No"}</small>
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 12 }}>
                {(role.role === "owner" || role.role === "moderator") && <button disabled={busy} onClick={() => void updateMember(member.id, member.is_suspended ? "unsuspend" : "suspend")} style={secondaryButton}>{member.is_suspended ? "Restore account" : "Suspend account"}</button>}
                {role.role === "owner" && <button disabled={busy} onClick={() => void updateMember(member.id, member.is_verified ? "unverify" : "verify")} style={button}>{member.is_verified ? "Remove verification" : "Mark verified"}</button>}
              </div>
            </article>
          ))}
          <h2 style={{ marginTop: 32 }}>Profile photo review</h2>
          {photos.length === 0 ? <p>No photos are waiting for review.</p> : <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill,minmax(210px,1fr))", gap: 14 }}>
            {photos.map(photo => <article key={photo.id} style={reportCard}>
              <strong>{photo.display_name}</strong>
              {photo.signed_url ? <img src={photo.signed_url} alt="Pending member profile" style={{ width: "100%", aspectRatio: "4 / 5", objectFit: "cover", borderRadius: 10, marginTop: 10 }} /> : <p>Preview unavailable</p>}
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button disabled={busy} onClick={() => void moderatePhoto(photo.id, "approved")} style={button}>Approve</button>
                <button disabled={busy} onClick={() => void moderatePhoto(photo.id, "rejected")} style={secondaryButton}>Reject</button>
              </div>
            </article>)}
          </div>}
          <h2 style={{ marginTop: 32 }}>Safety reports</h2>
          {reports.length === 0 ? <p>No reports found, or the queue has not loaded yet.</p> : reports.map(report => (
            <article key={report.id} style={reportCard}>
              <div style={{ display: "flex", justifyContent: "space-between", gap: 12, flexWrap: "wrap" }}>
                <strong>{report.reason}</strong><span style={pill}>{report.status}</span>
              </div>
              <p>{report.details || "No additional details supplied."}</p>
              <small>Reported account: {report.reported_user_id}<br/>Submitted: {new Date(report.created_at).toLocaleString()}</small>
              {(role.role === "owner" || role.role === "moderator") && report.status !== "resolved" && report.status !== "dismissed" &&
                <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 14 }}>
                  <button disabled={busy} onClick={() => void updateReport(report.id, "reviewing")} style={secondaryButton}>Mark reviewing</button>
                  <button disabled={busy} onClick={() => void updateReport(report.id, "resolved")} style={button}>Resolve</button>
                  <button disabled={busy} onClick={() => void updateReport(report.id, "dismissed")} style={secondaryButton}>Dismiss</button>
                </div>}
            </article>
          ))}
          <p style={{ fontSize: 12, color: "#74636c", marginTop: 24 }}>All moderation updates are sent through server-side role checks and recorded in the audit log.</p>
        </section>
      : <section style={panel}>
          <h2>Administrator sign in</h2>
          <p>Only accounts provisioned in the BEELOVED admin_roles table can enter. Ordinary member accounts are denied.</p>
          <form onSubmit={signIn}>
            <label style={label}>Email</label>
            <input value={email} onChange={e => setEmail(e.target.value)} type="email" autoComplete="username" required style={input}/>
            <label style={label}>Password</label>
            <input value={password} onChange={e => setPassword(e.target.value)} type="password" autoComplete="current-password" required style={input}/>
            <button disabled={busy} type="submit" style={button}>{busy ? "Checking…" : "Sign in"}</button>
          </form>
        </section>}
      {message && <p role="alert" style={{ color: "#9a2944" }}>{message}</p>}
      <p style={{ fontSize: 12, color: "#74636c", marginTop: 28 }}>BEELOVED admin is independent from SOLIN GREEN. Keep deployment access restricted and use HTTPS.</p>
    </main>
  );
}

const panel: React.CSSProperties = { background: "white", border: "1px solid #eadde3", borderRadius: 18, padding: 24, marginTop: 24 };
const label: React.CSSProperties = { display: "block", marginTop: 14, marginBottom: 6, fontWeight: 700 };
const input: React.CSSProperties = { boxSizing: "border-box", width: "100%", padding: 12, border: "1px solid #d8cbd1", borderRadius: 8 };
const button: React.CSSProperties = { marginTop: 12, padding: "11px 16px", border: 0, borderRadius: 9, background: "#8b315b", color: "white", fontWeight: 700, cursor: "pointer" };
const secondaryButton: React.CSSProperties = { marginTop: 12, padding: "10px 14px", border: "1px solid #d8cbd1", borderRadius: 9, background: "white", color: "#54213d", cursor: "pointer" };
const reportCard: React.CSSProperties = { border: "1px solid #eadde3", borderRadius: 12, padding: 16, marginTop: 14 };
const pill: React.CSSProperties = { borderRadius: 99, background: "#f4e8ee", padding: "4px 10px", fontSize: 12 };
