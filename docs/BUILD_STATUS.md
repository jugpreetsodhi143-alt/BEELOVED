# BEELOVED build status

Last repository work: December 12, 2026. This file is the single status checklist; update it after each verified change.

## Implemented in source

- [x] Independent GitHub repository and project structure.
- [x] Flutter email/password sign-up and sign-in.
- [x] Server-enforced 18+ onboarding rule.
- [x] Required foreground location permission during onboarding; precise coordinates stored in the private profile row.
- [x] Profile photo upload to a private bucket with pending moderation state.
- [x] Discovery within 100 km using private coordinates; app receives only a distance rounded to 5 km and selected profile fields.
- [x] Likes through a validated database function; mutual match and conversation creation.
- [x] Basic match list and one-to-one text messaging.
- [x] Block and report actions; blocked/suspended pairs cannot discover or message each other.
- [x] Admin sign-in with database-backed roles.
- [x] Admin member suspension/verification, pending photo moderation, report review and audit writes.
- [x] Protected private media and short-lived signed photo URL Edge Function source.
- [x] GitHub Actions source for Flutter/admin checks.
- [x] Encrypted PostgreSQL + private profile-media backup workflow source for Google Drive.

## Not yet configured or verified

- [ ] Create/confirm the separate BEELOVED Supabase project and apply all three migrations in order.
- [ ] Deploy the `profile-photo-url` Edge Function.
- [ ] Configure Supabase Auth, rate limits, email confirmation and account recovery.
- [ ] Provision the owner role using [ADMIN_SETUP.md](ADMIN_SETUP.md).
- [ ] Configure and deploy the private admin web app.
- [ ] Add all backup secrets, run a manual encrypted Drive backup and complete a restore drill.
- [ ] Enable/inspect GitHub Actions and get green Flutter, Android and admin build results. No workflow runs were returned during the last check.
- [ ] Add profile editing and rejected-photo replacement/deletion.
- [ ] Add phone/identity/age assurance beyond date-of-birth self-declaration.
- [ ] Add preference filters, compatibility ranking, push notifications and realtime chat.
- [ ] Add account deletion/data export, privacy policy, terms, safety guidelines and support process.
- [ ] Complete security/privacy review, performance testing and Play Store compliance.
- [ ] Produce and verify a release-signed Android App Bundle and a separate admin deployment.

## Launch gate

Do not invite public users or call this production-ready until every configuration item and test gate above is completed. Never use SOLIN GREEN credentials, data, storage or deployments for BEELOVED.
