export default function Home() {
  return (
    <main style={{ maxWidth: 900, margin: "72px auto", padding: 24 }}>
      <p style={{ color: "#9d426c", fontWeight: 700, letterSpacing: 3 }}>BEELOVED</p>
      <h1>Admin console foundation</h1>
      <p>This private operations dashboard is scaffolded but not yet connected to admin authentication or moderation services.</p>
      <section style={{ background: "white", border: "1px solid #eadde3", borderRadius: 16, padding: 20, marginTop: 24 }}>
        <h2>Before enabling access</h2>
        <ul>
          <li>Implement server-side role verification and protected routes.</li>
          <li>Add report review, account actions and audit logs.</li>
          <li>Never expose service-role credentials in browser code.</li>
          <li>Restrict deployment access to approved administrators.</li>
        </ul>
      </section>
    </main>
  );
}
