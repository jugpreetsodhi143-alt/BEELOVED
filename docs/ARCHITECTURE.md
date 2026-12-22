# BEELOVED architecture

BEELOVED is an Android-first dating product with a separately deployed Next.js admin console and a dedicated Supabase backend.

## Components

- `apps/mobile`: Flutter Android client with authentication, adult onboarding, discovery, likes, mutual matches, chat, block/report actions and BEELOVED Vibes music playlists.
- `apps/admin`: Next.js admin console with session verification, database-backed admin roles, member suspension/verification and report review APIs.
- `supabase/migrations`: schema, constraints, RLS, safe discovery/matching RPCs, conversations, messages, private profile media and admin audit tables.
- Supabase Auth: member identity and sessions.
- Supabase Postgres: profiles, likes, matches, blocks, reports, conversations, messages, admin roles and audit logs.
- Supabase Storage: private profile media bucket.
- Music: authorised HTTPS music links, private/shared/collaborative playlists, match-only invitations and music shares inside matched conversations. BEELOVED does not host copyrighted audio.
- `backup`: scheduled worker exports PostgreSQL and private profile media, encrypts the archive with GPG AES-256 and uploads it to Google Drive through OAuth.

## Security controls

- Mobile/browser clients use only the public anon key. Service-role credentials and Google OAuth secrets stay server-side.
- RLS is enabled on user-owned tables. User clients cannot insert likes directly; the `like_profile` RPC checks blocks and creates mutual matches transactionally.
- Discovery and match RPCs return selected public fields only. Exact GPS coordinates are not returned by discovery.
- A database trigger enforces the adult age rule at onboarding and prevents members from self-setting verification or suspension flags.
- Profile photo metadata can be submitted as pending only; members cannot approve their own media.
- Blocking suppresses discovery, match visibility and chat access.
- Admin APIs validate the session and `admin_roles` membership server-side on every request. No public policy allows self-provisioning admin roles.
- Admin member/report changes are recorded in `admin_audit_logs`.
- Private profile media is stored in a non-public bucket and user paths are scoped by authenticated user ID.
- Backups are encrypted before upload. The encryption passphrase must be stored separately from Google Drive.

## Required setup

1. Create a new BEELOVED Supabase project. Never reuse SOLIN GREEN resources or credentials.
2. Apply migrations in numeric order:
   - `202612120001_initial_schema.sql`
   - `202612120002_matching_messaging_safety.sql`
   - `202612120003_admin_and_private_storage.sql`
   - `202612140001_music_vibes.sql`
3. Configure email confirmation, password policy, rate limits and abuse controls in Supabase Auth.
4. Provision the project owner using the trusted SQL instructions in [ADMIN_SETUP.md](ADMIN_SETUP.md).
5. Configure the mobile app with the BEELOVED URL and public anon key only.
6. Deploy `apps/admin` with the public URL/anon key and server-only service-role key. Follow [ADMIN_SETUP.md](ADMIN_SETUP.md).
7. Configure all backup secrets listed in [backup/README.md](../backup/README.md), run a manual backup and complete a restore drill.

## Remaining launch work

This is an implementation foundation, not a certified production service. Profile editing and rejected-photo replacement/deletion, account deletion/export, preferences and compatibility ranking, push notifications, realtime chat, phone/identity verification, advanced abuse detection, privacy/legal documentation, security review and comprehensive end-to-end tests remain before public launch. The photo URL Edge Function must be deployed separately.

Location permission must be explained and requested only when the member uses location-based discovery. Store precise coordinates privately and expose only a coarse area or approximate distance. Never show live or exact GPS coordinates to other members.
