# EduLearn

**EduLearn: A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4, 5, and 6 in Philippine Cultural College**

A role-based learning platform for Grade 4–6 students at Philippine Cultural College. It has a student app (gamified quests in 3D quarter worlds, with the Gabay bilingual helper), a teacher website and an admin website. All three share one Firebase backend.

**Team:** Compas, Mark Lester J. · Gañola, Shierrellane Mae M. · Magallanes, Jean L. · Rey, Quinjoa D. · Siguen, Jeremie Brandon R.

> **New here? Open [START_HERE.md](START_HERE.md)**: install, run all three apps locally, and sign in.

---

## Status (23 October 2026)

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

1. In the Firebase console: enable the Blaze plan (needed for Cloud Functions and Storage), Authentication (Email/Password for staff, Anonymous for students), Firestore in `asia-southeast1`, Storage, and App Check (Play Integrity for Android, reCAPTCHA v3 for web).
2. Teacher and admin websites: run `flutterfire configure` in `apps/teacher_web` and `apps/admin_web`. Build with `--dart-define=FIREBASE_RECAPTCHA_SITE_KEY=…`. Both apps refuse to start live without it.
3. Rules, functions and hosting, from the repository root:
   ```bash
   python tools/merge-rules.py --check
   firebase use live
   firebase deploy --only firestore:rules,firestore:indexes,storage
   firebase deploy --only functions       # deploys both codebases
   (cd apps/teacher_web && flutter build web --release)
   (cd apps/admin_web && flutter build web --release)
   firebase deploy --only hosting
   ```
   The admin site needs its own hosting site first: `firebase hosting:sites:create <admin-site-id>`, then `firebase target:apply hosting admin <admin-site-id>` (and `teacher` for the default site).
4. First administrator: they sign up once, then `cd tools/admin && npm install && node make_admin.mjs --project edulearn-students-6f82 --email <their email>`. After that, admins add teachers and other admins in the admin website.
5. Student app: a release build uses the registered live project. It needs a school-owned signing key and Play Integrity registration before distribution (see `apps/student_app/docs/firebase-backend.md`).
