# START HERE — EduLearn

**Live pilot:** Open https://edulearn-students-6f82.web.app/ for the teacher/admin portals and Android download. Read [the connected release guide](docs/connected-pilot-release.md) for scope, private demo credentials location, signing backup, and deployment commands.

The instructions below run the legacy Firebase version locally. Use synthetic students only.

---

## A. Install these once

| Program | Version | Check it works |
|---|---|---|
| Flutter | **3.41 or newer** (Dart 3.11; the student app needs it) | `flutter --version` |
| Node.js | **22 LTS** (required by Cloud Functions, CI and integration verification) | `node --version` |
| Java (JDK) | **21 or newer**, used by the Firebase emulators | `java -version` |
| Google Chrome | any | |
| Python | 3.x, only to regenerate security rules | `python --version` |
| Android Studio | only for building or running the Android app | |

## B. Get the code and set up (once)

Clone the repository (keep it out of OneDrive and paths with spaces if you can), then run **`1-setup`** in the root folder: double-click `1-setup.bat` on Windows, or `./1-setup.sh` on Mac/Linux. It installs the Firebase CLI, Flutter packages for all three apps, both Cloud Functions codebases and the demo-data tool.

## C. Run it — pick one option

### Option A — everyday development (Windows, Mac, Linux)

Live reload: save a file and the app updates.

| # | Run | What happens |
|---|---|---|
| 1 | `2-start-firebase` | Firebase emulators start. **Keep this window open.** Wait for "All emulators ready". |
| 2 | `3-load-demo-data` | First time, or to reset: loads the demo school (3 classes, 68 students, classwork, chats…). |
| 3 | `4-run-teacher-website` | Teacher website at http://localhost:5050 |
| 4 | `5-run-admin-website` | Admin website at http://localhost:5100 |
| 5 | Student app, from `apps/student_app`:<br>`node firebase/functions/scripts/seed-emulator.js` (once, prints a student code)<br>`flutter run -d chrome --dart-define-from-file=firebase/emulator.defines.json --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1` | Student app in Chrome, connected to the emulators |

| Sign in to | Email / number | Password / code |
|---|---|---|
| Teacher website (demo school) | `jean@edulearn.test` | `edulearn123` |
| Admin website | `admin@edulearn.test` | `edulearn123` |
| Teacher website (the student fixture's class) | `teacher-local@example.test` | `Local-emulator-only-4821` |
| Student app | student number `QA-001` | the code printed by `seed-emulator.js`, also saved in `apps/student_app/firebase/emulator-qa.json` |

In VS Code you can also pick **Teacher website**, **Admin website**, **Both websites** or **Student app (web, emulators)** under Run and Debug (step 1 must be running).

### Option B — all three apps at once, prebuilt (Windows)

Closest to how the apps behave when deployed; no live reload.

```powershell
./tools/start-local.ps1 -BuildWeb    # first time; afterwards ./tools/start-local.ps1
node tools/seed-demo.cjs             # once; creates the accounts below and a student passcode
```

Wait for `All emulators ready` in `work/emulators.log`.

| Open | Address |
|---|---|
| Admin website | http://127.0.0.1:5173 |
| Teacher website | http://127.0.0.1:5174 |
| Student app (web) | http://127.0.0.1:5175 |
| Firebase Emulator UI | http://127.0.0.1:4000 |

Sign in with `admin@edulearn.test` or `teacher@edulearn.test`, password `EduLearn-demo-4821!`. The student is **Demo Learner**: the student number and passcode are in `work/tester-credentials.json`. Run `node tools/seed-demo.cjs --web-student` for a second learner.

> **Don't mix the two demo data sets.** Both create `admin@edulearn.test`, with different passwords, in the same saved emulator data (`.emulator-data/`). To switch options, stop the emulators and delete `.emulator-data/` first.

## D. Stop and save

- **Option A:** press **Ctrl+C** in the Firebase window. That saves the data, so next time you only need steps 1, 3 and 4.
- **Option B:** run `./tools/save-local.ps1` before shutting down.

## E. Try the connected workflow

1. **Admin:** create a teacher, a Grade 4–6 class and a student. Copy the student's passcode before closing the dialog.
2. **Teacher → Student App:** publish a text lesson or upload a PDF/TXT. In **Classwork**, publish a quiz with a future deadline.
3. **Student app:** sign in with the student number and passcode. Open **Classroom**, read the lesson and answer the quiz. The teacher sees it in **Submissions** and **Gradebook**.
4. **Teacher → Student App:** lock a chapter, and the student's actions there are rejected until you unlock it. Guardian report previews are generated here too; no email is sent.
5. **Teacher → Classes → Request New Class:** the request appears in the admin's **Class Requests**. Teachers can't create classes themselves.

## F. Android

- **Android emulator:** from `apps/student_app`, run `flutter run --dart-define-from-file=firebase/emulator.defines.json`. It reaches your computer through `10.0.2.2`.
- **Physical phone (USB):** run `./tools/connect-android.ps1` after plugging in, and keep the emulators running. A phone's own `127.0.0.1` is not your laptop.
- **Release builds** use the live project, which isn't set up yet (see README → Going live).

## G. Where things are

- Screens: `apps/<app>/lib/features/<page>/`. For example, `apps/teacher_web/lib/features/dashboard/` is the teacher homepage.
- Shared models and math: `packages/edulearn_core`. Theme and widgets: `packages/edulearn_ui`.
- Backend: `firebase/functions` (teacher/admin) and `apps/student_app/firebase/functions` (student). Which one owns what: `docs/adr/001-backend-ownership.md`.
- Security rules: edit the `*.source.rules` files, then run `python tools/merge-rules.py`. Never edit `firebase/firestore.rules` directly.

## H. Checks before you push

```powershell
./tools/verify.ps1               # analysis, all unit tests, rules checks
./tools/verify.ps1 -Integration  # also the emulator integration suite (stop your emulators first)
```

## I. If something goes wrong

| Message | Fix |
|---|---|
| `Port 8080 is not open` / `port taken` | Another emulator is still running. Close every Firebase/Java window (or end `java.exe` in Task Manager) and start again. |
| `firebase-tools no longer supports Java version before 21` | Install Java 21, reopen the terminal and run step 1 again. |
| `Failed to load function definition … Timeout after 10000` | Windows took too long to load the functions. `2-start-firebase` and `start-local.ps1` already allow 60–90 s; restart them. |
| Sign-in says the email or password is wrong | Load the demo data for the option you're using (step 2 or `seed-demo.cjs`) while the emulators run. Check you're not mixing option A and B accounts. |
| Pages stay loading / `connection refused` on `127.0.0.1:8080` | The emulators aren't running. Start them and wait for "All emulators ready". |
| `permission-denied` everywhere after an update | The emulators are using old rules or functions. Restart them. |
| `Failed to bind … port = 5050` | The website is already open elsewhere. The run scripts try the next free port (5051…). |
| `'flutter' / 'node' / 'firebase' is not recognized` | Reopen the terminal after installing; restart the computer if it still fails. |
| `minSdkVersion … cannot be smaller than 23` | Set `minSdk = 23` in `apps/<app>/android/app/build.gradle.kts`. |
| `requested "node" version "22" doesn't match … "24"` | Harmless. |
