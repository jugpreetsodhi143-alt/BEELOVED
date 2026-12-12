# BEELOVED

BEELOVED is an Android-first dating product focused on genuine connections, profile verification, privacy and member safety. It is a standalone project and must remain fully separate from SOLIN GREEN.

## Repository structure

- `apps/mobile` — Flutter Android app: email/password authentication, adult profile onboarding and initial discovery/like flow.
- `apps/admin` — Next.js private admin sign-in with database-backed admin-role verification.
- `supabase/migrations` — PostgreSQL schema, RLS policies, matching, messaging foundations, private media and admin roles.
- `backup` — encrypted database and private Storage export/upload worker for Google Drive.
- `.github/workflows` — automated code checks and scheduled encrypted backup workflow.
- `docs/ARCHITECTURE.md` — architecture and security principles.

## Current implementation status

The repository now contains working implementation foundations, but it is **not yet production-ready**. The mobile app has account sign-in/sign-up, adult profile onboarding and basic discovery/like calls. Database migrations include profile privacy, adult onboarding enforcement, likes/matches, blocks, reports, conversations/messages, private photo metadata and admin authorization. The admin console verifies a signed-in user's database role.

Still required before the test-and-launch phase:
- Complete the user experience for profile photos, preferences, match list, messaging, block/report and account deletion.
- Implement server-side admin moderation endpoints and audit logging.
- Configure and validate Supabase Auth, database migrations, private Storage and administrator provisioning.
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

Do not apply them to SOLIN GREEN.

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
