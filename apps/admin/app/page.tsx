"use client";

import { useEffect, useMemo, useState } from "react";
import { createBrowserClient } from "@supabase/ssr";

type AdminRole = { role: "owner" | "moderator" | "support" };
type Report = { id: string; reporter_id: string; reported_user_id: string; reason: string; details: string; status: string; created_at: string };
type Member = { id: string; display_name: string; gender: string | null; birth_date: string; bio: string; city: string | null; country_code: string | null; is_verified: boolean; is_suspended: boolean; onboarding_complete: boolean; created_at?: string; name_last_changed_at?: string | null; location_updated_at?: string | null };
type Photo = { id: string; user_id: string; position: number; display_name: string; signed_url: string | null; created_at?: string };
type Section = "overview" | "members" | "photos" | "reports";

export default function Home() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
  const anon = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY ?? "";
  const client = useMemo(() => url && anon ? createBrowserClient(url, anon) : null, [url, anon]);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [role, setRole] = useState<AdminRole | null>(null);
  const [sessionReady, setSessionReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(false);
  const [message, setMessage] = useState("");
  const [reports, setReports] = useState<Report[]>([]);
  const [members, setMembers] = useState<Member[]>([]);
  const [photos, setPhotos] = useState<Photo[]>([]);
  const [section, setSection] = useState<Section>("overview");
  const [search, setSearch] = useState("");
  const [memberFilter, setMemberFilter] = useState("all");
  const [reportFilter, setReportFilter] = useState("active");
  const [reasonDialog, setReasonDialog] = useState<{kind:"member"|"photo";id:string;action:string;title:string}|null>(null);
  const [actionReason, setActionReason] = useState("");
  const [selectedMember, setSelectedMember] = useState<Member | null>(null);
  const [noticeTitle, setNoticeTitle] = useState("");
  const [noticeBody, setNoticeBody] = useState("");
  const [sendingNotice, setSendingNotice] = useState(false);
  const [deleteConfirmation, setDeleteConfirmation] = useState("");
  const [deletingMember, setDeletingMember] = useState(false);

  async function verifyAdmin() {
    if (!client) { setSessionReady(true); return; }
    const { data: { user } } = await client.auth.getUser();
    if (!user) { setRole(null); setSessionReady(true); return; }
    const { data, error } = await client.from("admin_roles").select("role").eq("user_id", user.id).maybeSingle();
    if (!error && data) setRole(data as AdminRole);
    else {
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
    if (!response.ok) throw new Error(payload.error ?? "Could not load safety reports.");
    setReports(payload.reports ?? []);
  }
  async function loadMembers() {
    const response = await fetch("/api/admin/members", { cache: "no-store" });
    const payload = await response.json();
    if (!response.ok) throw new Error(payload.error ?? "Could not load member accounts.");
    setMembers(payload.members ?? []);
  }
  async function loadPhotos() {
    const response = await fetch("/api/admin/photos", { cache: "no-store" });
    const payload = await response.json();
    if (!response.ok) throw new Error(payload.error ?? "Could not load photo review queue.");
    setPhotos(payload.photos ?? []);
  }
  async function refreshAll() {
    setLoading(true); setMessage("");
    try { await Promise.all([loadReports(), loadMembers(), loadPhotos()]); }
    catch (error) { setMessage(error instanceof Error ? error.message : "Some dashboard data could not be loaded."); }
    finally { setLoading(false); }
  }
  useEffect(() => { if (role) void refreshAll(); }, [role]);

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
    try {
      const response = await fetch("/api/admin/reports", { method: "PATCH", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id, status }) });
      const payload = await response.json();
      if (!response.ok) throw new Error(payload.error ?? "Could not update report.");
      await loadReports();
    } catch (error) { setMessage(error instanceof Error ? error.message : "Could not update report."); }
    finally { setBusy(false); }
  }
  function updateMember(userId: string, action: string) {
    setActionReason("");
    setReasonDialog({kind:"member",id:userId,action,title:action==="suspend"?"Suspend member account":action==="unsuspend"?"Restore member account":action==="verify"?"Verify member":"Remove verification"});
  }
  async function moderatePhoto(id: string, status: string) {
    setActionReason("");
    setReasonDialog({kind:"photo",id,action:status,title:status==="approved"?"Approve profile photo":"Reject profile photo"});
  }
  async function confirmReasonAction() {
    const pending = reasonDialog;
    const reason = actionReason.trim();
    if (!pending || reason.length < 3) { setMessage("Please enter a reason of at least 3 characters."); return; }
    setBusy(true); setMessage("");
    try {
      const response = pending.kind === "member"
        ? await fetch("/api/admin/members", { method: "PATCH", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ userId: pending.id, action: pending.action, reason }) })
        : await fetch("/api/admin/photos", { method: "PATCH", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id: pending.id, status: pending.action, reason }) });
      const payload = await response.json();
      if (!response.ok) throw new Error(payload.error ?? "Could not update member.");
      if (pending.kind === "member") await loadMembers(); else await loadPhotos();
      setReasonDialog(null); setActionReason("");
    } catch (error) { setMessage(error instanceof Error ? error.message : "Could not complete this action."); }
    finally { setBusy(false); }
  }

  async function sendMemberNotification() {
    if (!selectedMember || noticeTitle.trim().length < 1 || noticeBody.trim().length < 1) {
      setMessage("Enter a notification title and message."); return;
    }
    setSendingNotice(true); setMessage("");
    try {
      const response = await fetch("/api/admin/notifications", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ userId: selectedMember.id, title: noticeTitle.trim(), body: noticeBody.trim() }),
      });
      const payload = await response.json();
      if (!response.ok) throw new Error(payload.error ?? "Could not send notification.");
      setNoticeTitle(""); setNoticeBody("");
      setMessage("Notification sent to " + selectedMember.display_name + ".");
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not send notification.");
    } finally { setSendingNotice(false); }
  }

  async function permanentlyDeleteMember() {
    if (!selectedMember || deleteConfirmation !== "DELETE") {
      setMessage("Type DELETE exactly to confirm permanent account removal.");
      return;
    }
    setDeletingMember(true); setMessage("");
    try {
      const response = await fetch("/api/admin/members/delete", {
        method: "DELETE",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ userId: selectedMember.id, confirmation: deleteConfirmation }),
      });
      const payload = await response.json();
      if (!response.ok) throw new Error(payload.error ?? "Could not permanently delete this account.");
      const deletedName = selectedMember.display_name;
      setMembers(current => current.filter(member => member.id !== selectedMember.id));
      setSelectedMember(null);
      setDeleteConfirmation("");
      setMessage("Permanently deleted the account for " + deletedName + ".");
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not permanently delete this account.");
    } finally {
      setDeletingMember(false);
    }
  }

  async function signOut() {
    await client?.auth.signOut();
    setRole(null); setReports([]); setMembers([]); setPhotos([]); setMessage("Signed out.");
  }

  const filteredMembers = members.filter(member => {
    const q = search.toLowerCase();
    const matchesSearch = !q || [member.display_name, member.city ?? "", member.id].some(value => value.toLowerCase().includes(q));
    const matchesFilter = memberFilter === "all" || (memberFilter === "verified" && member.is_verified) || (memberFilter === "unverified" && !member.is_verified) || (memberFilter === "suspended" && member.is_suspended);
    return matchesSearch && matchesFilter;
  });
  const filteredReports = reports.filter(report => {
    const q = search.toLowerCase();
    const matchesSearch = !q || [report.reason, report.details, report.reported_user_id, report.reporter_id].some(value => (value ?? "").toLowerCase().includes(q));
    const matchesFilter = reportFilter === "all" || (reportFilter === "active" && !["resolved", "dismissed"].includes(report.status)) || report.status === reportFilter;
    return matchesSearch && matchesFilter;
  });
  const pendingReports = reports.filter(report => !["resolved", "dismissed"].includes(report.status)).length;
  const verifiedMembers = members.filter(member => member.is_verified).length;
  const suspendedMembers = members.filter(member => member.is_suspended).length;

  if (!client) return <main className="login-shell"><div className="login-card"><Brand/><h1>Admin setup required</h1><p>Add the BEELOVED Supabase URL and public key to this Vercel project. The service-role key must remain server-side only.</p></div></main>;
  if (!sessionReady) return <main className="login-shell"><div className="login-card"><Brand/><p>Checking secure administrator session…</p></div></main>;
  if (!role) return <main className="login-shell"><form className="login-card" onSubmit={signIn}><Brand/><span className="eyebrow">RESTRICTED ACCESS</span><h1>Welcome back.</h1><p className="muted">Sign in with an account provisioned in the BEELOVED administrator role list.</p><label>Email address</label><input value={email} onChange={e => setEmail(e.target.value)} type="email" autoComplete="username" required placeholder="admin@example.com"/><label>Password</label><input value={password} onChange={e => setPassword(e.target.value)} type="password" autoComplete="current-password" required placeholder="Your password"/><button className="primary wide" disabled={busy}>{busy ? "Verifying access…" : "Sign in securely"} <span>→</span></button>{message && <p className="notice">{message}</p>}<p className="tiny">Protected BEELOVED operations · HTTPS only</p></form></main>;

  return <main className="app-shell">
    <aside className="sidebar">
      <Brand/>
      <div className="workspace"><span className="workspace-dot"/> PRIVATE WORKSPACE <span className="workspace-chevron">⌄</span></div>
      <div className="nav-label">WORKSPACE</div>
      <nav>
        {([{id:"overview",icon:"◫",label:"Overview"},{id:"members",icon:"♙",label:"Members",count:members.length},{id:"photos",icon:"▧",label:"Photo review",count:photos.length},{id:"reports",icon:"⚑",label:"Safety reports",count:pendingReports}] as {id:Section;icon:string;label:string;count?:number}[]).map(item=><button key={item.id} className={section===item.id?"nav-item active":"nav-item"} onClick={()=>{setSection(item.id);setSearch("");}}><span className="nav-icon">{item.icon}</span>{item.label}{item.count ? <span className="nav-count">{item.count}</span>:null}</button>)}
      </nav>
      <div className="sidebar-bottom"><div className="secure-box"><span>✦</span><div><strong>Safety first</strong><small>Every admin action is permission-checked and audited.</small></div></div><div className="admin-mini"><div className="avatar">{role.role.slice(0,1).toUpperCase()}</div><div className="admin-details"><strong>{role.role} account</strong><small>BEELOVED administrator</small></div><button className="signout-icon" onClick={signOut} title="Sign out">↗</button></div></div>
    </aside>
    <section className="main-area">
      <header className="topbar"><div className="breadcrumb">Workspace <span>/</span> <strong>{section==="overview"?"Overview":section==="members"?"Members":section==="photos"?"Photo review":"Safety reports"}</strong></div><div className="top-actions"><span className="secure-pill"><i/> Secure session</span><button className="refresh" onClick={()=>void refreshAll()} disabled={loading}>↻ <span>{loading?"Refreshing":"Refresh"}</span></button><button className="signout-top" onClick={signOut}>Sign out</button></div></header>
      <div className="content">
        <div className="page-heading"><div><span className="eyebrow">BEELOVED OPERATIONS</span><h1>{section==="overview"?"Good day, Admin.":section==="members"?"Member accounts":section==="photos"?"Photo moderation":"Safety reports"}</h1><p>{section==="overview"?"A clear view of your community and its safety activity.":section==="members"?"Review member profiles and manage account status.":section==="photos"?"Review submitted profile photos before they appear to the community.":"Review member reports and record the outcome of each case."}</p></div><div className="date-chip"><span>✧</span> PRIVATE ADMIN CONSOLE</div></div>
        {message && <div className="notice-banner" role="alert"><span>!</span>{message}<button onClick={()=>setMessage("")}>Dismiss</button></div>}
        {section==="overview" && <>
          <div className="stat-grid">
            <Stat label="Total member profiles" value={members.length} hint="Profiles returned by admin API" icon="♙"/>
            <Stat label="Pending photo reviews" value={photos.length} hint="Awaiting moderation" icon="▧" accent/>
            <Stat label="Open safety reports" value={pendingReports} hint="Require review or resolution" icon="⚑" warn={pendingReports>0}/>
            <Stat label="Verified members" value={verifiedMembers} hint={members.length?Math.round(verifiedMembers/members.length*100)+"% of loaded profiles":"No profiles loaded"} icon="✓"/>
          </div>
          <div className="overview-grid">
            <section className="surface"><div className="section-head"><div><span className="eyebrow">PRIORITY QUEUE</span><h2>Needs your attention</h2></div><span className="live-dot">LIVE DATA</span></div>
              <QueueRow icon="▧" title="Profile photo review" description="Check new photos for authenticity and policy compliance." count={photos.length} onClick={()=>setSection("photos")}/>
              <QueueRow icon="⚑" title="Safety reports" description="Investigate reports and document the outcome." count={pendingReports} onClick={()=>setSection("reports")}/>
              <QueueRow icon="♙" title="Member accounts" description="Review verification and account status." count={members.length} onClick={()=>setSection("members")}/>
            </section>
            <section className="surface"><span className="eyebrow">COMMUNITY HEALTH</span><h2>Account snapshot</h2><div className="health-row"><span>Verified profiles</span><strong>{verifiedMembers}</strong></div><div className="meter"><i style={{width:members.length?Math.min(100,verifiedMembers/members.length*100)+"%":"0%"}}/></div><div className="health-row"><span>Suspended accounts</span><strong>{suspendedMembers}</strong></div><div className="health-note">Counts reflect the latest records returned by the admin API (up to 100 members).</div></section>
          </div>
          <section className="surface recent"><div className="section-head"><div><span className="eyebrow">LATEST ACTIVITY</span><h2>Recent safety reports</h2></div><button className="text-link" onClick={()=>setSection("reports")}>View all →</button></div>
            {reports.slice(0,4).length===0?<Empty title="No reports found" detail="New member reports will appear here when submitted."/>:reports.slice(0,4).map(report=><div className="recent-row" key={report.id}><div className="report-symbol">⚑</div><div className="recent-copy"><strong>{report.reason}</strong><small>{report.details||"No additional details"} · {new Date(report.created_at).toLocaleDateString()}</small></div><Status value={report.status}/></div>)}
          </section>
        </>}
        {section==="members" && <section className="surface"><div className="section-head"><div><span className="eyebrow">COMMUNITY DIRECTORY</span><h2>All member profiles</h2><p className="muted">Showing up to 500 most recently created profiles.</p></div><span className="total-chip">{filteredMembers.length} results</span></div><div className="toolbar"><input className="search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="Search name, city or member ID…"/><select value={memberFilter} onChange={e=>setMemberFilter(e.target.value)}><option value="all">All members</option><option value="verified">Verified</option><option value="unverified">Not verified</option><option value="suspended">Suspended</option></select></div>
          {filteredMembers.length===0?<Empty title="No matching members" detail="Try another search or filter."/>:filteredMembers.map(member=><article className="member-row" key={member.id}><div className="member-avatar">{member.display_name.slice(0,1).toUpperCase()}</div><div className="member-main"><button type="button" className="text-link member-name-link" onClick={()=>{setSelectedMember(member);setNoticeTitle("");setNoticeBody("");}}>{member.display_name} ↗</button><small>{member.gender ? member.gender.replaceAll("_"," ") : "Gender not provided"} · {member.birth_date ? new Date(member.birth_date+"T00:00:00").toLocaleDateString() : "DOB unavailable"} · {member.city||"Location not provided"}</small><small>{member.bio || "No bio provided"} · Joined {member.created_at?new Date(member.created_at).toLocaleDateString():"date unavailable"}</small><small className="member-id">Member ID: {member.id}</small></div><div className="member-status"><Status value={member.is_suspended?"suspended":member.is_verified?"verified":"unverified"}/><small>{member.onboarding_complete?"Profile complete":"Onboarding incomplete"}</small></div><div className="row-actions">{(role.role==="owner"||role.role==="moderator")&&<button className="outline small" disabled={busy} onClick={()=>void updateMember(member.id,member.is_suspended?"unsuspend":"suspend")}>{member.is_suspended?"Restore":"Suspend"}</button>}{role.role==="owner"&&<button className="soft small" disabled={busy} onClick={()=>void updateMember(member.id,member.is_verified?"unverify":"verify")}>{member.is_verified?"Remove badge":"Verify"}</button>}</div></article>)}
        </section>}
        {section==="photos" && <section className="surface"><div className="section-head"><div><span className="eyebrow">MEMBER GENERATED CONTENT</span><h2>Pending photo review</h2><p className="muted">Approve only images that meet BEELOVED community standards.</p></div><span className="total-chip">{photos.length} pending</span></div>
          {photos.length===0?<Empty title="You're all caught up" detail="There are no profile photos waiting for review."/>:<div className="photo-grid">{photos.map(photo=><article className="photo-card" key={photo.id}>{photo.signed_url?<img src={photo.signed_url} alt="Private pending profile photo"/>:<div className="photo-missing">Preview unavailable</div>}<div className="photo-info"><strong>{photo.display_name}</strong><small>Position {photo.position+1} · {photo.created_at?new Date(photo.created_at).toLocaleDateString():"Recently submitted"}</small><div className="photo-actions"><button className="primary" disabled={busy} onClick={()=>void moderatePhoto(photo.id,"approved")}>✓ Approve</button><button className="outline" disabled={busy} onClick={()=>void moderatePhoto(photo.id,"rejected")}>Reject</button></div></div></article>)}</div>}
        </section>}
        {section==="reports" && <section className="surface"><div className="section-head"><div><span className="eyebrow">TRUST & SAFETY</span><h2>Member safety reports</h2><p className="muted">Handle each report consistently and record the correct outcome.</p></div><span className="total-chip">{pendingReports} active</span></div><div className="toolbar"><input className="search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="Search reason, details or member ID…"/><select value={reportFilter} onChange={e=>setReportFilter(e.target.value)}><option value="active">Active reports</option><option value="all">All reports</option><option value="reviewing">Reviewing</option><option value="resolved">Resolved</option><option value="dismissed">Dismissed</option></select></div>
          {filteredReports.length===0?<Empty title="No reports in this view" detail="There are no matching safety reports."/>:filteredReports.map(report=><article className="safety-card" key={report.id}><div className="safety-top"><div><span className="eyebrow">REPORTED ISSUE</span><h3>{report.reason}</h3></div><Status value={report.status}/></div><p>{report.details||"No additional details supplied."}</p><div className="safety-meta"><span>Reported account <strong>{report.reported_user_id}</strong></span><span>Received {new Date(report.created_at).toLocaleString()}</span></div>{(role.role==="owner"||role.role==="moderator")&&!["resolved","dismissed"].includes(report.status)&&<div className="row-actions"><button className="outline small" disabled={busy} onClick={()=>void updateReport(report.id,"reviewing")}>Mark reviewing</button><button className="primary small" disabled={busy} onClick={()=>void updateReport(report.id,"resolved")}>Resolve report</button><button className="soft small" disabled={busy} onClick={()=>void updateReport(report.id,"dismissed")}>Dismiss</button></div>}</article>)}
        </section>}

        {selectedMember && <div className="modal-backdrop" role="presentation" onMouseDown={e=>{if(e.target===e.currentTarget&&!sendingNotice)setSelectedMember(null);}}>
          <section className="reason-modal member-detail-modal" role="dialog" aria-modal="true" aria-labelledby="member-detail-title">
            <span className="eyebrow">MEMBER PROFILE · PRIVATE ADMIN VIEW</span>
            <h2 id="member-detail-title">{selectedMember.display_name}</h2>
            <div className="member-detail-grid">
              <div><small>Gender</small><strong>{selectedMember.gender?.replaceAll("_"," ") || "Not provided"}</strong></div>
              <div><small>Date of birth</small><strong>{selectedMember.birth_date ? new Date(selectedMember.birth_date+"T00:00:00").toLocaleDateString() : "Not available"}</strong></div>
              <div><small>City / area</small><strong>{selectedMember.city || "Not provided"}</strong></div>
              <div><small>Country</small><strong>{selectedMember.country_code || "Not provided"}</strong></div>
              <div><small>Joined</small><strong>{selectedMember.created_at ? new Date(selectedMember.created_at).toLocaleString() : "Not available"}</strong></div>
              <div><small>Location last refreshed</small><strong>{selectedMember.location_updated_at ? new Date(selectedMember.location_updated_at).toLocaleString() : "Not available"}</strong></div>
              <div><small>Name last changed</small><strong>{selectedMember.name_last_changed_at ? new Date(selectedMember.name_last_changed_at).toLocaleString() : "Not changed"}</strong></div>
              <div><small>Account status</small><strong>{selectedMember.is_suspended ? "Suspended" : selectedMember.is_verified ? "Verified" : "Not verified"}</strong></div>
            </div>
            <div className="member-detail-bio"><small>About this member</small><p>{selectedMember.bio || "No bio provided."}</p><small>Member ID</small><p className="member-id">{selectedMember.id}</p></div>
            <div className="divider-line"/>
            <span className="eyebrow">SEND PRIVATE IN-APP NOTIFICATION</span>
            <label htmlFor="notice-title">Notification title</label>
            <input id="notice-title" value={noticeTitle} onChange={e=>setNoticeTitle(e.target.value)} maxLength={120} placeholder="e.g. Profile update required"/>
            <label htmlFor="notice-body">Message</label>
            <textarea id="notice-body" value={noticeBody} onChange={e=>setNoticeBody(e.target.value)} maxLength={2000} rows={4} placeholder="Write a respectful message to this member…"/>
            <div className="reason-actions">
              <button type="button" className="outline" disabled={sendingNotice} onClick={()=>setSelectedMember(null)}>Close</button>
              <button type="button" className="primary" disabled={sendingNotice||!noticeTitle.trim()||!noticeBody.trim()} onClick={()=>void sendMemberNotification()}>{sendingNotice?"Sending…":"Send notification"}</button>
            </div>
          </section>
        </div>}

        {reasonDialog && <div className="modal-backdrop" role="presentation" onMouseDown={e=>{if(e.target===e.currentTarget&&!busy)setReasonDialog(null);}}>
          <form className="reason-modal" role="dialog" aria-modal="true" aria-labelledby="reason-title" onSubmit={e=>{e.preventDefault();void confirmReasonAction();}}>
            <span className="eyebrow">ADMIN ACTION · AUDIT REQUIRED</span>
            <h2 id="reason-title">{reasonDialog.title}</h2>
            <p className="muted">Enter a clear reason. This will be saved in the administrator audit log.</p>
            <label htmlFor="action-reason">Reason (required)</label>
            <textarea id="action-reason" value={actionReason} onChange={e=>setActionReason(e.target.value)} maxLength={500} minLength={3} rows={4} required placeholder="Explain why this action is necessary…" autoFocus/>
            <div className="reason-count">{actionReason.length}/500 characters</div>
            <div className="reason-actions"><button type="button" className="outline" disabled={busy} onClick={()=>setReasonDialog(null)}>Cancel</button><button type="submit" className="primary" disabled={busy||actionReason.trim().length<3}>{busy?"Saving…":"Confirm action"}</button></div>
          </form>
        </div>}
        <footer className="footer"><span>♥ BEELOVED · Built around trust and genuine connection.</span><span>Admin role: <strong>{role.role}</strong> · Secure server-side checks enabled</span></footer>
      </div>
    </section>
  </main>;
}

function Brand(){return <div className="brand"><span className="brand-mark">b</span><span>BEELOVED<small>ADMIN STUDIO</small></span></div>}
function Stat({label,value,hint,icon,accent,warn}:{label:string;value:number;hint:string;icon:string;accent?:boolean;warn?:boolean}){return <article className="stat-card"><div className={"stat-icon "+(accent?"pink":warn?"amber":"")}>{icon}</div><span className="stat-label">{label}</span><strong className="stat-value">{value.toLocaleString()}</strong><small>{hint}</small></article>}
function QueueRow({icon,title,description,count,onClick}:{icon:string;title:string;description:string;count:number;onClick:()=>void}){return <button className="queue-row" onClick={onClick}><span className="queue-icon">{icon}</span><span className="queue-copy"><strong>{title}</strong><small>{description}</small></span><span className="queue-count">{count}</span><span className="queue-arrow">→</span></button>}
function Status({value}:{value:string}){const tone=value==="verified"||value==="approved"||value==="resolved"?"green":value==="suspended"||value==="rejected"||value==="open"?"red":value==="reviewing"?"amber":"neutral";return <span className={"status "+tone}>{value.replaceAll("_"," ")}</span>}
function Empty({title,detail}:{title:string;detail:string}){return <div className="empty-state"><span>✧</span><strong>{title}</strong><p>{detail}</p></div>}
