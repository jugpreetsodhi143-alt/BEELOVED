# BEELOVED

BEELOVED is an Android-first dating product focused on genuine connections, profile verification, privacy and user safety. This repository is the initial source foundation for the mobile app, private admin console and Supabase backend.

## Repository structure

- `apps/mobile` — Flutter Android app starter.
- `apps/admin` — Next.js private admin console starter.
- `supabase/migrations` — initial PostgreSQL schema and row-level security policies.
- `docs/ARCHITECTURE.md` — architecture, security principles and setup notes.

## Current status

The initial source files are committed. This is a scaffold, not a finished or deployed product. Authentication screens, profile onboarding, matching/discovery, messaging, moderation tools, admin authorization, automated tests and deployment pipelines still need implementation and verification.

## Backend setup

1. Create a dedicated Supabase project for BEELOVED (do not reuse SOLIN GREEN credentials or data).
2. Apply `supabase/migrations/202612120001_initial_schema.sql`.
3. Configure Auth and private Storage policies.
4. Run Flutter with:
   `flutter run --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY`
5. Configure the admin app using `apps/admin/.env.example`.

Never put service-role keys, Google OAuth client secrets or Drive refresh tokens in mobile/browser code. Google Drive backup must be implemented server-side and tested with restore drills before being relied upon.

## Location and privacy

Location permission may be required for discovery, but exact GPS coordinates must remain private. Other members should receive only a coarse area or approximate distance—not a live or exact location.

## Before launch

Complete age assurance, identity/phone verification, abuse prevention, reporting and blocking, content moderation, server-verified admin roles, privacy/legal review, security testing, backup/restore testing and Google Play compliance. A single account per person cannot be guaranteed by code alone; use layered verification and abuse detection.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for more detail.
