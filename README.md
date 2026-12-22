# BEELOVED

BEELOVED is an Android-first dating product focused on genuine connections, profile verification, privacy and member safety. It is a standalone project and must remain fully separate from SOLIN GREEN.

## Repository structure

- `apps/mobile` — Flutter Android app: authentication, adult onboarding, discovery, matches, chat and BEELOVED Vibes music playlists.
- `apps/admin` — Next.js private admin sign-in with database-backed admin-role verification.
- `supabase/migrations` — PostgreSQL schema, RLS policies, matching, messaging foundations, private media and admin roles.
- `backup` — encrypted database and private Storage export/upload worker for Google Drive.
- `.github/workflows` — automated code checks and scheduled encrypted backup workflow.
- `docs/ARCHITECTURE.md` — architecture and security principles.

## Current implementation status

The repository now contains working implementation foundations, but it is **not yet production-ready**. The mobile app includes email/password authentication, adult onboarding, required foreground location capture, private photo upload, moderated discovery, likes, mutual matches, text messaging, block and report actions. Database migrations include private-coordinate radius discovery, adult-age enforcement, protected verification flags, RLS, matching, messaging, private photo storage and admin roles. The admin console includes server-verified access, member actions, photo moderation, report review and audit writes.

Still required before the test-and-launch phase:
- Complete profile editing and rejected-photo replacement/deletion, preference filters, realtime chat and account deletion/export.
- Add phone/identity verification, abuse rate limits, push notifications and compatibility ranking.
- Configure and validate Supabase Auth, database migrations, private Storage, the photo URL Edge Function and administrator provisioning.
- Configure Google OAuth and GitHub Actions secrets; run the encrypted backup workflow and complete a restore drill.
- Add comprehensive automated tests, security review, privacy/legal documents, age/identity verification and Google Play release assets. See [docs/BUILD_STATUS.md](docs/BUILD_STATUS.md) for the current checklist.
- Verify CI builds and fix every reported issue.

## Separate infrastructure rule

Create a dedicated BEELOVED Supabase project. Do not reuse SOLIN GREEN projects, credentials, storage, users, deployments, billing or backups. The mobile app uses only the BEELOVED project URL and public anon key. Service-role keys and Google OAuth secrets belong only in protected server-side GitHub Actions secrets or server runtime secrets.

## Database setup

Apply these migrations in order to a **new, separate BEELOVED Supabase project**:

1. `supabase/migrations/202612120001_initial_schema.sql`
2. `supabase/migrations/202612120002_matching_messaging_safety.sql`
3. `supabase/migrations/202612120003_admin_and_private_storage.sql`
4. `supabase/migrations/202612140001_music_vibes.sql`
5. `supabase/migrations/202612220001_spotify_connections.sql`\n6. `supabase/migrations/202612220002_spotify_top_items.sql`

Do not apply them to SOLIN GREEN. Then deploy the photo URL Edge Function with `supabase functions deploy profile-photo-url`.

## Mobile local run

From `apps/mobile` (the Android platform folder is generated from the committed preparation script):

```bash
bash ../../scripts/prepare-android.sh
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR-BEELOVED-PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_BEELOVED_PUBLIC_ANON_KEY
```

Never place a service-role key in Flutter or browser code.

## Admin local run

From `apps/admin`, configure `.env.local` using `.env.example`, then:

```bash
npm install
npm run dev
```

Provision admin roles only from a trusted database session. Ordinary users must never be able to insert or modify their own admin role.

## Backups

See [docs/ADMIN_SETUP.md](docs/ADMIN_SETUP.md) for owner provisioning and [backup/README.md](backup/README.md) for required GitHub Actions secrets, encryption, Google Drive upload and recovery requirements. A backup is not considered reliable until a restore has been completed and verified.

## Privacy and safety

Exact GPS coordinates must remain private and must never be returned by discovery. Show only a coarse area or approximate distance. Location permission must be clearly explained and should be requested only when location-based discovery is used. Layer email/phone verification, age assurance, reporting, blocking, moderation and abuse detection; no software can guarantee one account per human.


## Spotify account connection

BEELOVED Vibes can link a member's Spotify identity using Spotify Authorization Code with PKCE. The app requests no additional Spotify scopes for the basic public profile connection. Spotify access and refresh tokens are stored only in Android secure storage on that device; the Supabase tables store only the Spotify account identifier, display name, public profile URL, avatar URL, and the user's top five artists and tracks. Spotify profile metadata and listening preferences are private to the account owner. Disconnecting removes the local tokens and the member's connection row.

Set the public Spotify Client ID at build time with `--dart-define=SPOTIFY_CLIENT_ID=...`. Register this exact HTTPS Spotify redirect URI in the Spotify Developer Dashboard: `https://beeloved-hwi7.vercel.app/spotify/callback`. The hosted callback forwards the returned code and state to the app's custom URI `com.beeloved.beeloved://spotify-callback`. Never put a Spotify Client Secret in the mobile app or repository.

**Spotify access-tier limitation:** newly created Spotify apps are on the Personal tier and are restricted to the app owner plus up to five allowlisted users. A customer-facing BEELOVED rollout requires Spotify Business access and Spotify approval. Until that is granted, test only with the app owner and allowlisted accounts. This connection links Spotify identity only; it does not enable in-app playback or import listening history.
