# Backup and restore — connected classroom

The Supabase projects are on the free plan, which has **no platform backups and no point-in-time
recovery**. The nightly job below is the only backup, so keep its secrets and passphrase safe.

## What is backed up (nightly, 02:00 Philippine time)

`.github/workflows/backup.yml` runs `tools/ops/backup.mjs`, then **restores that backup into a
throwaway Postgres 17 database and checks it** with `tools/ops/restore-check.mjs` before keeping it.

| Covered | How |
|---|---|
| Database: `public` and `private` schemas (all classroom data, answer keys, progress, receipts) with grants, row-level security and policies | `pg_dump` custom format |
| Auth users and identities (needed to restore sign-ins on Supabase) | `pg_dump` data of `auth.users`, `auth.identities` |
| Lesson files in the private `lesson-sources` bucket | downloaded with a SHA-256 manifest |
| A manifest of row counts per table, RLS-enabled tables, policies and file hashes | `manifest.json`; row counts are only recorded when they are stable across the dump |

**Not covered — record these separately:** Auth settings (SMTP sender and password, redirect
allowlist, token lifetimes), Edge Function secrets (`EDULEARN_TEACHER_URL`), Firebase Hosting
configuration (kept in `work/`), and function and site code (in Git and the release records).

The backup is encrypted (AES-256, PBKDF2 with 600,000 iterations) and kept as a private GitHub Actions
artifact for **14 days**. A run fails loudly if any step fails, including the restore check.

## One-time setup

Add four repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `EDULEARN_BACKUP_DB_URL` | Session-pooler connection string from Supabase → Project settings → Database, with the database password |
| `EDULEARN_SUPABASE_URL` | `https://<project-ref>.supabase.co` |
| `EDULEARN_SUPABASE_SERVICE_ROLE_KEY` | The project's service-role key |
| `EDULEARN_BACKUP_PASSPHRASE` | A long random passphrase. **Store a copy offline**; without it the backups cannot be read |

Then run the workflow once by hand (Actions → Nightly backup → Run workflow) and confirm it is green.
Scheduled runs use the workflow on the default branch (`main`).

## Restore (data loss or a bad change)

1. Download the newest `edulearn-backup` artifact and check it:
   `sha256sum -c edulearn-backup-*.sha256`
2. Decrypt and unpack (the passphrase is prompted for):
   `openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in edulearn-backup-*.tar.gz.enc -out backup.tar.gz && tar -xzf backup.tar.gz`
3. Rehearse first: restore into an empty local or disposable database and run
   `node tools/ops/restore-check.mjs backup postgresql://...empty-target...` — it must print `"pass": true`.
4. Restore into a **new** Supabase project (never over the damaged one until the new one is checked):
   1. Create the project; set Auth settings and the SMTP sender as recorded; deploy the three Edge
      Functions and set `EDULEARN_TEACHER_URL`.
   2. Load Auth users: `psql "$NEW_DB_URL" -f backup/auth-data.sql`
   3. Load application data with its security: `pg_restore --dbname "$NEW_DB_URL" --no-owner backup/database.dump`
      (a "schema public already exists" message is expected).
   4. Recreate the private `lesson-sources` bucket (10 MB limit, PDF and plain text only) and upload
      `backup/storage/**` to the same paths with the service-role key.
   5. Point `supabase/client.local.json` at the new project, rebuild and redeploy the portals and APKs
      following the release runbook, then run the post-deployment smoke tests.

## Responsibilities and drills

| Item | Owner | Cadence |
|---|---|---|
| Recovery owner (decides on and performs a restore) | _to be named by the school_ | — |
| Check the nightly job is green | recovery owner | weekly |
| Full restore rehearsal into an isolated database (step 3) | recovery owner | monthly, and before each release |
| Rotate the backup passphrase and service-role key if a team member with access leaves | recovery owner | as needed |
