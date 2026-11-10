# EduLearn

[![CI](https://github.com/kinminowa/edulearn/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/kinminowa/edulearn/actions/workflows/ci.yml)

**Connected classroom:** [Open EduLearn](https://edulearn-students-6f82.web.app/) · [Teacher portal](https://edulearn-students-6f82.web.app/teacher/) · [Admin portal](https://edulearn-students-6f82.web.app/admin/). The release uses Supabase for its backend and Firebase Hosting for static web assets. See [release scope and deployment](docs/connected-pilot-release.md).

**EduLearn: A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4, 5, and 6 in Philippine Cultural College**

A role-based learning platform for Grade 4–6 students at Philippine Cultural College. It has a student app (gamified quests in 3D quarter worlds, with the Gabay bilingual helper), a teacher website and an admin website. The live classroom pilot connects all three through Supabase.

**Team:** Compas, Mark Lester J. · Gañola, Shierrellane Mae M. · Magallanes, Jean L. · Rey, Quinjoa D. · Siguen, Jeremie Brandon R.

> **New here? Open [START_HERE.md](START_HERE.md)**: install, run all three apps locally, and sign in.

---

## Release status — 8 November 2026

| Area | Verified result |
|---|---|
| Live Android APK | Version 0.1.0, **build 32**, signed ARM64 (code 2032) and ARMv7 (code 1032), published at [classroom-pilot-v0.1.0-32](https://github.com/kinminowa/edulearn-downloads/releases/tag/classroom-pilot-v0.1.0-32) |
| Source | Commit `bb608b7`, merged into `main` by PR #13 (`2f2371b`); the website and both APKs were built from `bb608b7` |
| GitHub CI | Passed on the release commit (run 42461243143), the pull request (run 42467824018) and `main` (run 42469316743); the badge above tracks `main` |
| Public site | Live manifest reports `0.1.0+32` at `bb608b7`. Both APK downloads matched their full SHA-256 on 8 November; GitHub's download servers intermittently returned HTTP 504 during checks, so a download may need a retry |
| Production backend | Migration `20261108000100_admin_onboarding.sql` applied (additive). Edge Functions unchanged: `student-api` v8, `lesson-api` v3, `staff-admin` v3 |
| Administrator onboarding | The designated school administrator received the invitation, set a password and opened the admin dashboard (user-verified); backend shows an active admin profile and claim |
| Phone acceptance | **Not done for builds 31 and 32.** Build 28 passed enrollment, lesson, Level 1 completion and cold-restart progress on a TECNO Android 14 phone |
| Staff password reset | User-verified on the live teacher and admin portals (builds 26 and 29), including a real-inbox, cross-device admin reset |

Build 32 adds operator-only onboarding for the school's first administrator: a trusted operator runs `tools/admin/provision-first-admin.mjs`, and the administrator sets their own password from an expiring, single-use email link. There is no public admin sign-up or shared admin code. Build 31 added student classroom refresh on resume and class changes, immediate hiding of revoked classes, a clearer admin warning for teacher or grade changes, and accessible admin form labels. Recommendation: **ready with conditions** for the classroom pilot; complete phone acceptance before relying on the student refresh behavior in class.

- [Build 32 release report](docs/releases/2026-11-08-build-32.md) · [School administrator handover](docs/school-admin-handover.md)
- [Build 31 release report: hashes, checks, review, rollback and limitations](docs/releases/2026-11-07-build-31.md)
- [7 November audit of builds 24–30](docs/audit-2026-11-07.md)
- [Builds 27–29 and staff password reset](docs/releases/2026-11-07-builds-27-28.md)
- [System diagrams (architecture, DFDs, flowcharts, use cases)](docs/diagrams/README.md)
- Earlier: [26 October production release](docs/releases/2026-10-26-production-release.md) · [Android device acceptance](docs/audits/2026-10-26-android-device-acceptance.md) · [Grade 4–5 acceptance](docs/audits/2026-10-26-grade4-5-acceptance.md)

Verification covers the documented release scope, rather than full legacy portal parity or every Android device.

## Current backend and acceptance status

The active connected release uses Supabase Auth, Postgres, private Storage, Realtime, and authenticated Edge Functions. Firebase Hosting serves the static entry page and teacher/admin portals. The Firebase backend remains a separately tested legacy implementation and provides shared server-engine source; it is not the connected release's database or Auth service.

Only server-validated actions award game progress. Access policies restrict classroom data, answer keys and attempt history remain private, and revoked sessions are rejected. The connected classroom requires an internet connection.

Attendance, messaging, schedules, rewards management, school rollups/exports, guardian previews, push delivery, profile/cover uploads, and full legacy portal parity remain outside the connected release's scope. See the [scope document](docs/connected-pilot-release.md).

## Applications

| Part | Folder | State |
|---|---|---|
| Student app (Android first) | `apps/student_app` | 120 days each for Grades 4–6, shared Q1–Q4 gameplay and 18 characters, Gabay, lessons and classroom quizzes; live build 32 |
| Teacher website | `apps/teacher_web` | Live as the connected portal: lessons, announcements, classwork, grading, attendance, reminders and student progress. Older Firebase-era screens (messages, chapter-gate toggles, guardian reports) remain in the source but are not reachable in production |
| Admin website | `apps/admin_web` | Live: teachers, classes and codes, class requests, rosters and passcodes, settings, staff password reset, first-administrator invitation (operator-provisioned) |
| Connected backend | `supabase/` | Production migrations and three Edge Functions deployed and verified |
| Legacy Firebase backend | `firebase/` + `apps/student_app/firebase/functions` | Retained and tested through emulator integration; not the active connected backend |

Earlier [completion](COMPLETION-REPORT.md) and [review](AI_REVIEW.md) documents are historical snapshots. Use the dated production report and current CI results for release status. Existing portal pages do not imply that every legacy operation is migrated to Supabase.

## How it fits together

```
Android student app ─┐
Teacher website ─────┼── Supabase Auth + Postgres + private Storage
Admin website ───────┘     ├── student-api: server-validated game actions
                          ├── lesson-api: classroom lesson operations
                          ├── staff-admin: staff administration
                          └── Realtime: classroom change notifications

Firebase Hosting ── static entry page, portals, and APK download redirects
```

- **Who owns what:** [docs/adr/001-backend-ownership.md](docs/adr/001-backend-ownership.md). For example, only an admin creates classes and teacher accounts.
- **Current backend setup, migrations and tests:** [supabase/README.md](supabase/README.md).
- **Legacy Firebase data model, roles and rules:** [docs/architecture.md](docs/architecture.md).
- **Legacy rules maintenance:** edit `firebase/teacher-portal.source.rules` or `apps/student_app/firebase/student-access.source.rules`, then run `python tools/merge-rules.py`. It generates `firebase/firestore.rules`; this does not change Supabase access policies.

## Repository layout

```
edulearn/
├── START_HERE.md · README.md · COMPLETION-REPORT.md · AI_REVIEW.md
├── 1-setup … 5-run-admin-website   numbered scripts (.bat Windows, .sh Mac/Linux)
├── pubspec.yaml                    Dart workspace: three apps + three packages
├── firebase.json · .firebaserc     one Firebase project; default = local "demo-edulearn"
├── apps/
│   ├── student_app/                Flutter student app (+ its backend in firebase/functions)
│   ├── teacher_web/                Flutter teacher website
│   └── admin_web/                  Flutter admin website
├── packages/
│   ├── edulearn_core/              models, dates, report/rewards math (teacher + admin)
│   ├── edulearn_ui/                theme and shared widgets (teacher + admin)
│   └── edulearn_backend/           backend adapters shared by the apps
├── supabase/                       migrations, Edge Functions, engine generation and tests
├── firebase/                       rules, indexes, teacher-portal Cloud Functions
├── tools/                          local start/seed/verify scripts, rules generator
└── docs/                           architecture, ADRs, design reviews, curriculum notes, legacy docs
```

Page-by-page descriptions of the teacher and admin websites are in [docs/legacy/portal-readme.md](docs/legacy/portal-readme.md). Student app details are in [apps/student_app/README.md](apps/student_app/README.md) and `apps/student_app/docs/`.

## Checks

Use **Flutter 3.41.6**, **Node 22**, **npm 11.11.0**, and **Java 21** to match CI. npm is pinned because older versions resolve the audited dependency overrides differently. For the connected backend, follow [supabase/README.md](supabase/README.md); `START_HERE.md` also retains legacy Firebase emulator instructions.

Run everything (Windows):

```powershell
./tools/verify.ps1            # add -Integration to also run the emulator integration suite
```

Verification covers analysis, Flutter tests, student web logic, Supabase engine/handler/Postgres tests, both Firebase function suites, rules generation and rules tests, emulator integration, dependency compatibility, and release manifest validation. See the [CI workflow](.github/workflows/ci.yml). Hosted synthetic backend tests require an explicitly scoped disposable staging project; do not target production school records with the broad staging suite.

## Android release and distribution

Build 34 is the current public release ([build 34 report](docs/releases/2026-11-10-build-34.md)). A source push does not publish APKs or redeploy the website; follow the release steps below.

Release steps, run from the repository root on a clean, committed tree after bumping `version:` in `apps/student_app/pubspec.yaml` to a new, unused build number:

```powershell
node tools/build-release-web.mjs                 # teacher + admin portals
node tools/build-release-android.mjs             # signed ARM64 + ARMv7 APKs
node tools/verify-android-release.mjs            # package, version codes, certificate, hashes
node tools/publish-android-release.mjs --prepare # draft GitHub release with both APKs
node tools/publish-android-release.mjs --publish
node tools/stage-connected-release.mjs           # stage website, manifest and download redirects
node apps/student_app/firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js deploy --only hosting --project edulearn-students-6f82 --config work/firebase-live-hosting.json --non-interactive
node tools/check-connected-release.mjs --full-download
```

Keep a copy of the previous `work/live-web` (without `downloads/`) and its hosting config for rollback before staging.

Configure release signing locally. The ignored client configuration must contain only the intended backend, URL, and public client key. Keep privileged keys, signing material, passwords, and test sessions out of Git and client builds.

Package: `ph.edulearn.edulearn`; minimum Android 7/API 24; ARM64 version codes are 2000 + build and ARMv7 are 1000 + build (build 34: 2034 and 1034). Physical testing used TECNO Android 14; minimum SDK support is not a claim that every device was tested. See the [build 34 report](docs/releases/2026-11-10-build-34.md) for APK hashes and signing verification.

Distribution uses the separate public binary repository `kinminowa/edulearn-downloads` and Firebase Hosting download redirects. Publish the verified APKs, then update and verify the release manifest and redirects using the [release tooling](tools/publish-android-release.mjs) and [connected release guide](docs/connected-pilot-release.md).

An older debug-signed installation requires uninstalling before installing this release, which clears its local data. Future updates signed with the same release key can use the normal Android upgrade path. Preserve the release key.

The [Firebase go-live runbook](docs/go-live-runbook.md) remains a legacy reference; it is not the deployment path for the current Supabase release.
