# Connected classroom pilot — 24 October 2026

This is the historical pilot release note. Read the live `release.json` manifest
for the published version; local QA builds are separate. Current acceptance and
unreleased fixes are tracked in [the 26 October audit](audits/2026-10-26-system-audit.md).
The release checker now resolves the GitHub release tag from that manifest rather
than assuming this milestone's build number.

This release uses Supabase project `lxehcxtccgjlhzovsuzz` for Auth, Postgres, private lesson files, authenticated Edge Functions, and classroom change notifications. Existing Firebase Spark Hosting serves static web builds only. Signed APK downloads are hosted in the separate public binary-only GitHub repository `kinminowa/edulearn-downloads`; the source repository remains private. Firebase Cloud Functions and paid billing are not required. Spark Hosting rejects APK uploads, so its download paths redirect to GitHub Releases.

Public entry points:

- https://edulearn-students-6f82.web.app/
- https://edulearn-students-6f82.web.app/teacher/
- https://edulearn-students-6f82.web.app/admin/
- https://edulearn-students-6f82.web.app/downloads/edulearn-android.apk (ARM64)
- https://edulearn-students-6f82.web.app/downloads/edulearn-android-32bit.apk (older ARM phones)

## Included

Admin teacher account provisioning, password setup links, disable/enable, administrator roles, class creation and requests, student roster, join/recovery codes, and school settings. Teacher classroom workspace supports text/PDF/TXT lessons, announcements, quizzes and text assignments, server deadlines, saved starts, question/choice shuffling, retakes preserving the best score, reopening attempts, returning grades and feedback, and viewing student game progress. Android joins the same roster and exchanges lessons, classwork, submissions, grades, and server-validated game progress with that workspace.

Only payload-free classroom revision notifications and RLS-protected public rows enter Realtime. Answer keys and attempt history stay private. A periodic refresh remains available when a live connection drops. Updates require an internet connection.

## Scope and remaining acceptance

This is a classroom pilot, not completion of the full migration contract in `supabase-migration-acceptance.md`. Attendance, messaging, schedules, rewards management, school rollups and exports, guardian previews, push delivery, profile/cover uploads, and full legacy portal parity remain deferred. School reports show an explicit availability notice. The Firebase implementation stays on the migration branch as a reference; do not merge into `main` as full parity or run the old Firebase deployment script for this release.

The Android APK targets Android 7/API 24 or newer, version `0.1.0+2`. It is signed with a newly generated local release certificate, not the debug certificate. The private key and passwords are ignored under `apps/student_app/android/`; an ignored backup is under `work/android-signing-backup/`. Preserve this backup securely for future updates. A previous app signed with a different key cannot update in place; preserve needed local data before changing installations. Play Store distribution is not included.

Synthetic demo staff credentials and student join codes remain in ignored `work/edulearn-demo-accounts.json`. Never publish that file, the signing backup, access tokens, or service keys. Use the teacher portal to issue a replacement student code when a join code has already been consumed.

## Validation

- Dart analyzer: no issues.
- Student Flutter regression suite: 61 passed; teacher: 29 passed; admin: 10 passed.
- Backend suite: 21 tests cover real Postgres RLS, live role revocation, enrollment/recovery, server progress, grading/retakes, timer/shuffling, and private file lesson publishing.
- Hosted synthetic integration: Auth, admin class creation, student join, Grade 6 game state/action replay, denied forged progress writes, private data isolation, teacher disablement, Realtime classroom notifications, lesson file upload/read, denied outsider read and invalid PDF, student submission reaching teacher, and returned grade reaching student. Temporary actors and their class data are cleaned afterward.
- APK signature verified with Android `apksigner`; certificate SHA-256: `4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8`.
- Browser interaction and physical-phone acceptance are still required; automated backend tests and successful builds do not establish those checks.

## Repeat deployment

Keep `supabase/client.local.json` private with `BACKEND=supabase`, the project URL, and its public publishable key. Never use a service key in client build defines.

1. Run `npm test` in `supabase` and `dart analyze` at the root; run affected Flutter tests.
2. Push versioned migrations with the linked Supabase CLI and deploy the three Edge Functions (`student-api`, `lesson-api`, `staff-admin`). They authenticate tokens inside the handlers. The hosted `EDULEARN_TEACHER_URL` secret and Auth redirect allowlist point to the teacher URL above.
3. Build teacher/admin Flutter web releases with `flutter build web --release --wasm`, `--base-href /teacher/` and `/admin/` respectively, using `--dart-define-from-file=../../supabase/client.local.json` from each app directory. `--wasm` ships a WebAssembly build that browsers with WasmGC run instead of `main.dart.js` (others still load the JavaScript build); on an emulated mid-range phone CPU it cut the teacher login's main-thread blocking from 4.1 s to 1.8 s and its first frame from 6.7 s to 4.6 s. Do not add cross-origin isolation headers (COOP/COEP) for extra speed: they would break the Google sign-in popup.
4. Preserve the existing release key. Build Android using `flutter build apk --release --split-per-abi --build-number=<increment> --dart-define-from-file=../../supabase/client.local.json`. Verify signatures. Update version metadata in the staging script for subsequent releases.
5. Publish signed APKs to the binary-only GitHub release (the one-time `tools/publish-android-release.mjs` creates pilot tag `classroom-pilot-v0.1.0-2`; change its version/tag before a subsequent release). Run `node tools/stage-connected-release.mjs`. It stages public web builds and APK checksums, then creates a Hosting-only config that excludes APK bytes and redirects downloads to GitHub. It never copies credentials or signing files.
6. Publish with `node apps/student_app/firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js deploy --only hosting --project edulearn-students-6f82 --config work/firebase-live-hosting.json --non-interactive`.
7. Check root/portal/assets/APK HTTP responses and run `node scripts/test-connected.mjs` from `supabase`. Use synthetic accounts for phone testing.

## First school administrator

The first designated school administrator is set up by an authorized operator with the service-role-only command described in [the school administrator handover guide](school-admin-handover.md). Apply migration `20261108000100_admin_onboarding.sql` before running it. This deployment is a single-school system; the command does not create tenant isolation, public administrator registration, or an administrator key. It sends the existing Supabase Auth password-recovery email, which the recipient uses to choose their password. A command success records an email request, not proof of inbox delivery. Existing administrators and role management remain in place.

Free hosting and backend usage remain subject to the providers' free quotas. No paid plan has been enabled by this deployment.
