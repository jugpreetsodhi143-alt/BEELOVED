# BEELOVED architecture (starter)

BEELOVED is an Android-first dating product with a separately deployed admin web app.

## Components
- `apps/mobile`: Flutter Android client.
- `apps/admin`: Next.js admin console starter.
- `supabase/migrations`: database schema, constraints and row-level security.
- Supabase Auth: identity and sessions.
- Supabase Postgres: profiles, likes, matches, blocks and reports.
- Supabase Storage: private profile media buckets (configure policies before use).
- Google Drive: optional encrypted backup destination, implemented server-side only.

## Security principles
- Never put a Supabase service-role key, Google OAuth client secret, or Drive refresh token in either client app.
- Enable RLS on every user-owned table. The migration establishes baseline policies; review them before production.
- Public profile discovery must not return exact GPS coordinates. Require location permission for discovery, store coordinates privately, and expose only a coarse area/distance. Do not reveal a user's live or exact location to other users.
- Admin access must be granted through trusted server-side authorization, not a client-side role flag.
- Use private storage buckets, signed URLs, upload limits, image moderation and abuse reporting.
- A device/account cannot be guaranteed to represent one human. Add phone/email verification, rate limits, device-abuse detection and manual review before launch.

## Local setup
1. Install Flutter and Node.js.
2. Create a separate Supabase project for BEELOVED.
3. Apply `supabase/migrations/202612120001_initial_schema.sql`.
4. Configure Supabase Auth providers and private Storage buckets.
5. Run mobile with `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_ANON_KEY=...`.
6. Copy `apps/admin/.env.example` to `.env.local` and configure the public Supabase URL and anon key.
7. Implement and test server-side admin authorization before enabling admin operations.

This is a foundation, not a production-ready dating service. Security review, moderation workflows, age assurance, privacy/legal review, backup restore tests and end-to-end tests are required before public launch.
