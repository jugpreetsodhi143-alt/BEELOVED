# BEELOVED encrypted backups

The GitHub Actions workflow `.github/workflows/backup.yml` is designed to run daily and on manual dispatch. It exports the PostgreSQL database and the private `beeloved-profile-media` Storage bucket, creates an archive, encrypts it with GPG AES-256, then uploads only the encrypted archive to a dedicated Google Drive folder. The workflow removes its runner copy at the end.

## Required GitHub Actions secrets

Add these under **Repository → Settings → Secrets and variables → Actions**:

- `BEELOVED_DATABASE_URL`: connection string for the separate BEELOVED Supabase database.
- `BEELOVED_SUPABASE_URL`: BEELOVED project URL.
- `BEELOVED_SUPABASE_SERVICE_ROLE_KEY`: BEELOVED service-role key. Server workflow only; never put this in app code.
- `BEELOVED_BACKUP_ENCRYPTION_PASSPHRASE`: a long, unique passphrase. Store a recovery copy offline; losing it makes backups unrecoverable.
- `BEELOVED_GOOGLE_CLIENT_ID`, `BEELOVED_GOOGLE_CLIENT_SECRET`, `BEELOVED_GOOGLE_REFRESH_TOKEN`: OAuth credentials with Google Drive API access (the refresh token must have the Drive scope).

Use only BEELOVED credentials. Never reuse SOLIN GREEN credentials. Do not paste secrets into chat, source files, screenshots or issue reports.

## Important limitations

- The workflow is not active until every secret is configured and a successful manual run is verified.
- A successful upload is not proof that a restore works. Before launch, restore a backup into a separate test Supabase project and verify database records and media files.
- Keep the GPG passphrase separate from Google Drive. Anyone who obtains both the Drive backup and passphrase can decrypt it.
- This workflow currently covers the database and the named profile-media bucket. Add any future private buckets to the export process before using them in production.
- GitHub Actions availability and runtime limits depend on the GitHub plan and repository settings.

## Recovery outline

1. Download the encrypted archive from the BEELOVED-Encrypted-Backups Drive folder.
2. Decrypt it in a trusted local environment with the offline passphrase: `gpg --output beeloved-backup.tar.gz --decrypt beeloved-backup.tar.gz.gpg`.
3. Extract and inspect the dump before restoring.
4. Restore into a new, separate BEELOVED recovery Supabase project using the matching PostgreSQL client version and Supabase-supported restore procedure.
5. Re-upload the exported media files to the private `beeloved-profile-media` bucket.
6. Verify login, profiles, media, likes, matches, reports and messaging before switching any production traffic.

Do not test recovery against the live production project.
