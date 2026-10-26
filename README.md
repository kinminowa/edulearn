# EduLearn

**Live classroom pilot:** [Open EduLearn](https://edulearn-students-6f82.web.app/) for the teacher/admin portals and Android download. This release shares one Supabase backend; Firebase serves static hosting only. See [release scope and deployment](docs/connected-pilot-release.md). The legacy Firebase development instructions below remain for reference.

**EduLearn: A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4, 5, and 6 in Philippine Cultural College**

A role-based learning platform for Grade 4–6 students at Philippine Cultural College. It has a student app (gamified quests in 3D quarter worlds, with the Gabay bilingual helper), a teacher website and an admin website. The live classroom pilot connects all three through Supabase.

**Team:** Compas, Mark Lester J. · Gañola, Shierrellane Mae M. · Magallanes, Jean L. · Rey, Quinjoa D. · Siguen, Jeremie Brandon R.

> **New here? Open [START_HERE.md](START_HERE.md)**: install, run all three apps locally, and sign in.

---

Latest device evidence: [QA17 passed physical acceptance on TECNO Android14](docs/audits/2026-10-26-android-device-acceptance.md), including all18 characters, four worlds, audio, progression and recovery.

## Current backend and acceptance status

The active classroom pilot uses Supabase; Firebase Hosting serves its web assets.
The Firebase backend remains a separately tested legacy implementation, not the
pilot's database or Auth service. Run verification with Node **22**.
See [final 26 October audit](docs/audits/2026-10-26-final-system-audit.md) for current evidence
and unresolved acceptance gates. Local QA fixes are not automatically deployed
to the production pilot.

## Historical implementation status (23 October 2026)

| Part | Folder | State |
|---|---|---|
| Student app (Android first; web for testing) | `apps/student_app` | Built. Enrollment, quests Q1–Q4 for Grade 6, Gabay, classroom quizzes. Grade 4–5 content and a physical-device playthrough are still outstanding |
| Teacher website | `apps/teacher_web` | Built. Every sidebar page plus the **Student App** page (lessons, quest plans, chapter gates, guardian report previews) |
| Admin website | `apps/admin_web` | Built. Teachers, classes and codes, class requests, rosters and passcodes, reports, settings |
| Backend | `firebase/` + `apps/student_app/firebase/functions` | Verified on the local emulators. **Not deployed:** the live project has no billing, Auth or Storage set up |

What is verified, partly verified or missing is recorded in [COMPLETION-REPORT.md](COMPLETION-REPORT.md). Open review findings are in [AI_REVIEW.md](AI_REVIEW.md).

## How it fits together

```
apps/student_app ─┐                      ┌─ teacher-portal functions (TypeScript, firebase/functions)
apps/teacher_web ─┼── Firebase Auth ─────┤    people, roles, classes, codes, triggers, rollups
apps/admin_web  ──┘   Firestore/Storage  └─ edulearn functions (JavaScript, apps/student_app/firebase/functions)
                      (one rules file)        enrollment, progress, quests, lessons, grading, guardian reports
```

- **Who owns what:** [docs/adr/001-backend-ownership.md](docs/adr/001-backend-ownership.md). For example, only an admin creates classes and teacher accounts.
- **Data model, function list, roles and rules:** [docs/architecture.md](docs/architecture.md).
- **Security rules:** edit `firebase/teacher-portal.source.rules` or `apps/student_app/firebase/student-access.source.rules`, then run `python tools/merge-rules.py`. It writes the deployed `firebase/firestore.rules` and fails if a patch no longer applies.

## Repository layout

```
edulearn/
├── START_HERE.md · README.md · COMPLETION-REPORT.md · AI_REVIEW.md
├── 1-setup … 5-run-admin-website   numbered scripts (.bat Windows, .sh Mac/Linux)
├── pubspec.yaml                    Dart workspace: three apps + two packages
├── firebase.json · .firebaserc     one Firebase project; default = local "demo-edulearn"
├── apps/
│   ├── student_app/                Flutter student app (+ its backend in firebase/functions)
│   ├── teacher_web/                Flutter teacher website
│   └── admin_web/                  Flutter admin website
├── packages/
│   ├── edulearn_core/              models, dates, report/rewards math (teacher + admin)
│   └── edulearn_ui/                theme and shared widgets (teacher + admin)
├── firebase/                       rules, indexes, teacher-portal Cloud Functions
├── tools/                          local start/seed/verify scripts, rules generator
└── docs/                           architecture, ADRs, design reviews, curriculum notes, legacy docs
```

Page-by-page descriptions of the teacher and admin websites are in [docs/legacy/portal-readme.md](docs/legacy/portal-readme.md). Student app details are in [apps/student_app/README.md](apps/student_app/README.md) and `apps/student_app/docs/`.

## Checks

Run everything (Windows):

```powershell
./tools/verify.ps1            # add -Integration to also run the emulator integration suite
```

It runs `flutter analyze` (errors fail; warnings are reported), Flutter tests for all apps and packages, both backends' unit tests, the rules-generation check and the Firestore rules tests. The same checks run on GitHub Actions (`.github/workflows/ci.yml`).

## Going live (not done yet)

Everything runs on local emulators until the school's Firebase project is ready. The live project is `edulearn-students-6f82` (`firebase use live`).

Follow **[docs/go-live-runbook.md](docs/go-live-runbook.md)**. It lists the console setup (billing and budget, Auth, Storage, App Check), the deploy steps, the first administrator, the Android release key and the post-launch checks, each marked with who does it and its status. Deploys go through `./tools/deploy-live.ps1`: by default it only checks prerequisites and prints the plan, and it deploys only with `-Execute`.
