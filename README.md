# EduLearn

[![CI](https://github.com/kinminowa/edulearn/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/kinminowa/edulearn/actions/workflows/ci.yml)

**Connected classroom:** [Open EduLearn](https://edulearn-students-6f82.web.app/) · [Teacher portal](https://edulearn-students-6f82.web.app/teacher/) · [Admin portal](https://edulearn-students-6f82.web.app/admin/). The release uses Supabase for its backend and Firebase Hosting for static web assets. See [release scope and deployment](docs/connected-pilot-release.md).

**EduLearn: A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4, 5, and 6 in Philippine Cultural College**

A role-based learning platform for Grade 4–6 students at Philippine Cultural College. It has a student app (gamified quests in 3D quarter worlds, with the Gabay bilingual helper), a teacher website and an admin website. The live classroom pilot connects all three through Supabase.

**Team:** Compas, Mark Lester J. · Gañola, Shierrellane Mae M. · Magallanes, Jean L. · Rey, Quinjoa D. · Siguen, Jeremie Brandon R.

> **New here? Open [START_HERE.md](START_HERE.md)**: install, run all three apps locally, and sign in.

---

## Release status — 26 October 2026

| Area | Verified result |
|---|---|
| Production Android APK | Version 0.1.0, build 21, signed ARM64; upgraded and tested on TECNO Android 14. Earlier build 18 also has an ARMv7 artifact |
| Production backend | Session-security migrations verified; `student-api` version 8 deployed with the 120-day Grade 4–5 expansion; `lesson-api` and `staff-admin` version 3 |
| Production phone smoke | Grades 4 and 5 passed enrollment, Andres carry-over, teacher lesson reading, Day 1 completion, Level 2, exact saved-state preservation after cold restart, and the shared 120-level map on build 21. Grade 6 passed the earlier build 18 smoke; its catalog is unchanged |
| Physical-device acceptance | Grades 4–5 passed eight representative new-quarter lesson cases plus QA20 map/upgrade checks. Earlier QA17 passed 25/25 cases covering all 18 characters, four worlds, audio, movement, settings, progression, and recovery |
| Automated verification | Expanded suite: 12/12 Firebase integration scenarios, all app/portal suites, 37 student-function cases, 58 Supabase cases, world navigation, type checking and rules checks passed. All 120 days per grade are covered by engine tests |
| GitHub CI | Both `checks` and `integration` passed for the expansion in [run 40293005979](https://github.com/kinminowa/edulearn/actions/runs/40293005979); the badge above tracks current `main` |
| APK distribution | Build 21 ARM64 is verified locally; public APK download links have **not** been updated by this operation |

The Grade 4–5 expansion contains 120 distinct learning days per grade (360 total), using the same gameplay, characters, controls and quarter maps. Grade 6 content is unchanged. See the [Grade 4–5 content and migration report](docs/quarter-worlds/07-grade4-5-expansion.md) for sources and progress preservation, and the [Grade 4–5 acceptance report](docs/audits/2026-10-26-grade4-5-acceptance.md) for build hashes and executed checks. Newly authored content and translations await teacher review. An APK installed locally or source pushed to GitHub does not automatically update public downloads.

Verification covers the documented release scope, rather than full legacy portal parity or every Android device.

The Grade 4–5 expansion passed both GitHub jobs (`checks` and `integration`) in [run 40293005979](https://github.com/kinminowa/edulearn/actions/runs/40293005979), using Node 22 and Flutter 3.41.6. This includes all 12 Firebase integration scenarios, the app/portal tests, backend tests, type checking and Firestore rules checks. Dependency audits of Supabase and both Firebase function trees report zero known vulnerabilities.

- [Production release report: build, APK hashes, backend rollout, and phone results](docs/releases/2026-10-26-production-release.md)
- [Android physical-device acceptance](docs/audits/2026-10-26-android-device-acceptance.md)
- [Final audit and production follow-up](docs/audits/2026-10-26-final-system-audit.md)

## Current backend and acceptance status

The active connected release uses Supabase Auth, Postgres, private Storage, Realtime, and authenticated Edge Functions. Firebase Hosting serves the static entry page and teacher/admin portals. The Firebase backend remains a separately tested legacy implementation and provides shared server-engine source; it is not the connected release's database or Auth service.

Only server-validated actions award game progress. Access policies restrict classroom data, answer keys and attempt history remain private, and revoked sessions are rejected. The connected classroom requires an internet connection.

Attendance, messaging, schedules, rewards management, school rollups/exports, guardian previews, push delivery, profile/cover uploads, and full legacy portal parity remain outside the connected release's scope. See the [scope document](docs/connected-pilot-release.md).

## Applications

| Part | Folder | State |
|---|---|---|
| Student app (Android first) | `apps/student_app` | 120 days each for Grades 4–6, shared Q1–Q4 gameplay and 18 characters, Gabay, lessons and classroom quizzes; Grade 4–5 production phone smoke passed on build 21 |
| Teacher website | `apps/teacher_web` | Built. Every sidebar page plus the **Student App** page (lessons, quest plans, chapter gates, guardian report previews) |
| Admin website | `apps/admin_web` | Built. Teachers, classes and codes, class requests, rosters and passcodes, reports, settings |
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

The production backend is deployed and build 18 passed the documented phone smoke checks. Public distribution of the new APK is the remaining release step. Existing hosted download links may still serve the earlier pilot; a source push does not publish APKs or redeploy the backend.

From `apps/student_app`, build with the intended production configuration:

```powershell
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --build-number=18 --dart-define-from-file=../../supabase/client.local.json
```

Configure release signing locally. The ignored client configuration must contain only the intended backend, URL, and public client key. Keep privileged keys, signing material, passwords, and test sessions out of Git and client builds.

Package: `ph.edulearn.edulearn`; minimum Android 7/API 24; build 18 ABI version codes: 2018 (ARM64) and 1018 (ARMv7). Physical testing used TECNO Android 14; minimum SDK support is not a claim that every device was tested. See the [production report](docs/releases/2026-10-26-production-release.md) for APK hashes and signing verification.

Distribution uses the separate public binary repository `kinminowa/edulearn-downloads` and Firebase Hosting download redirects. Publish the verified APKs, then update and verify the release manifest and redirects using the [release tooling](tools/publish-android-release.mjs) and [connected release guide](docs/connected-pilot-release.md).

An older debug-signed installation requires uninstalling before installing this release, which clears its local data. Future updates signed with the same release key can use the normal Android upgrade path. Preserve the release key.

The [Firebase go-live runbook](docs/go-live-runbook.md) remains a legacy reference; it is not the deployment path for the current Supabase release.
