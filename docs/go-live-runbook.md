# Go-live runbook — live Firebase project `edulearn-students-6f82`

**Current zero-upgrade classroom pilot:** use [connected-pilot-release.md](connected-pilot-release.md). It uses Supabase and existing Firebase static Hosting; no Blaze upgrade is required. The paid Firebase backend instructions below are retained only as a legacy alternative.

Ordered steps for the legacy Firebase backend follow. **Owner** steps happen in the Firebase/Google Cloud console and may cost money. `tools/deploy-live.ps1` belongs to that legacy backend, not the Supabase pilot.

Update the **Status** column as you go.

## Current state (checked read-only, 23 October 2026)

| Item | State |
|---|---|
| Project `edulearn-students-6f82` ("EduLearn Student App") | Exists; the CLI is signed in as the project member |
| Registered apps | Android `ph.edulearn.edulearn`, web "EduLearn Preview". **No teacher/admin web apps yet** |
| Hosting | Default site `edulearn-students-6f82.web.app` only. No admin site, no deploy targets |
| Cloud Functions | Listing fails, so not enabled (needs Blaze billing) |
| Billing, Auth providers, Storage bucket, App Check | Not set up according to COMPLETION-REPORT.md; recheck in the console |
| Teacher/admin websites | Still configured for `demo-edulearn` |
| Android release signing | `android/key.properties` support added; **no school upload key yet** (release builds fall back to the debug key) |

## A. Console setup (Owner)

| # | Step | Status |
|---|---|---|
| A1 | **Billing:** upgrade to Blaze (Spark doesn't run Cloud Functions). Add a **budget with alerts** (e.g. ₱500/month at 50/90/100 %) in Google Cloud → Billing → Budgets. | |
| A2 | **Authentication:** enable **Email/Password** (staff) and **Anonymous** (students). Under Settings → Authorized domains, add the teacher/admin hosting domains once they exist. | |
| A3 | **Firestore:** confirm the default database is in `asia-southeast1`. | |
| A4 | **Storage:** create the default bucket in `asia-southeast1`. Then add the lifecycle rule from `firebase/storage-lifecycle.json` (deletes `reports/` files after 30 days): Cloud Console → Cloud Storage → bucket → Lifecycle, or `gcloud storage buckets update gs://<bucket> --lifecycle-file=firebase/storage-lifecycle.json`. | |
| A5 | **App Check, web:** register reCAPTCHA v3 and keep the **site key** for B4. | |
| A6 | **App Check, Android:** register Play Integrity with the app's SHA-256 (from the upload key in D1, or Play App Signing). Turn on **enforcement** for Firestore/Storage only after the C smoke test passes; the `edulearn` callables already enforce it. | |
| A7 | **Data protection:** the school decides consent and retention for minors' data (Philippine Data Privacy Act, RA 10173) before entering real student names. Until then, use only synthetic accounts. | |

## B. Configure and deploy (Dev, after A1–A5)

| # | Step | Status |
|---|---|---|
| B1 | `dart pub global activate flutterfire_cli`, then `flutterfire configure --project edulearn-students-6f82` in `apps/teacher_web` and in `apps/admin_web` (web platform). This registers two web apps and replaces `lib/firebase_options.dart`. Commit the result. | |
| B2 | Hosting sites: `firebase hosting:sites:create edulearn-admin` (or another free ID), then `firebase target:apply hosting teacher edulearn-students-6f82` and `firebase target:apply hosting admin edulearn-admin`. Commit `.firebaserc`. | |
| B3 | `./tools/verify.ps1 -Integration` (must pass; the deploy script checks it). | |
| B4 | `$env:FIREBASE_RECAPTCHA_SITE_KEY = '<A5 site key>'`, then `./tools/deploy-live.ps1` (dry run): every preflight line must be `ok`. | |
| B5 | `./tools/deploy-live.ps1 -Only rules -Execute`, then `-Only storage -Execute` once the bucket exists (A4) | |
| B6 | `./tools/deploy-live.ps1 -Only functions -Execute` (both codebases; first deploy takes several minutes) | |
| B7 | `./tools/deploy-live.ps1 -Only hosting -Execute`. Teacher site at `https://edulearn-students-6f82.web.app`, admin site at `https://<admin-site>.web.app`. | |
| B8 | Add both hosting domains to Auth → Authorized domains (A2). | |

## C. First administrator and smoke test

| # | Step | Status |
|---|---|---|
| C1 | The principal (or a delegate) creates an account: on the live teacher site, or Auth → Add user in the console. | |
| C2 | On a machine with the Google Cloud CLI: `gcloud auth application-default login`, then `cd tools/admin && npm install && node make_admin.mjs --project edulearn-students-6f82 --email <their email>`. (`gcloud` is not installed on the current dev laptop.) | |
| C3 | Run `docs/acceptance-checklist.md` sections 1–3 on the live sites with **synthetic** accounts. | |
| C4 | Delete the synthetic accounts and classes, then turn on App Check enforcement (A6). | |

## D. Student app release (Android)

| # | Step | Status |
|---|---|---|
| D1 | **School** creates the upload key (`apps/student_app/android/key.properties.example` has the `keytool` command) and keeps it plus the passwords in the school's password manager. Losing it blocks app updates. | |
| D2 | Add the key's SHA-1/SHA-256 to the Android app in Firebase project settings (and App Check, A6). | |
| D3 | On the build machine, create `apps/student_app/android/key.properties` (never committed). Then from `apps/student_app`: `flutter build appbundle --release --dart-define-from-file=firebase/android.defines.json`. | |
| D4 | Play Console: create the app, upload to **Internal testing**, install on a test phone and run checklist section 4. | |
| D5 | Production release when the school approves content (Grade 4–5) and C3/D4 pass. | |

## E. After launch

- Watch **Functions → Logs** and the budget alerts for the first weeks.
- Before each deploy: `./tools/verify.ps1 -Integration`, then `./tools/deploy-live.ps1` (dry run), then `-Execute`.
- `nightlyRollup`, `publishScheduled*` and `weeklyGuardianReports` only run on live (the emulators skip schedules). Check their first runs in the logs.
- Guardian **email** delivery is not implemented (previews only). Student push notifications are not verified.
