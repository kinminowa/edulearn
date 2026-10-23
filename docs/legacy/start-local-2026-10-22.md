# EduLearn · free connected testing (legacy, 22 October 2026)

> **Superseded on 2026-10-23** by [START_HERE.md](../../START_HERE.md), which covers this Windows all-in-one setup as "Option B". Kept as the record of the 22 October verification setup.

This workspace combines the existing student app with the current teacher/admin repository. All local apps use Firebase project `demo-edulearn`, isolated from the registered live project. No billing account is required. Use synthetic students only.

Build prerequisites: Flutter 3.41/Dart 3.11 or compatible, Node.js, Java 21+, and an Android SDK for APK builds. They were available on this laptop during verification.

## Open the running apps

- Admin: http://127.0.0.1:5173
- Teacher: http://127.0.0.1:5174
- Student web test: http://127.0.0.1:5175
- Firebase Emulator UI: http://127.0.0.1:4000

Admin: `admin@edulearn.test` · Teacher: `teacher@edulearn.test`.
Both use the **local-only** password `EduLearn-demo-4821!`.

The student's official name is `Demo Learner`. Use the current student number and personal passcode recorded in `work/tester-credentials.json`. A separate browser learner is provided while other synthetic accounts are used for Android verification. Reissuing a code invalidates the previous code. These accounts exist only in your emulator, not in live Firebase.

## Restart later

Open PowerShell in this directory:

```powershell
./tools/start-local.ps1
```

On a clean checkout, install dependencies first:

```powershell
flutter pub get
npm --prefix firebase/functions ci
npm --prefix apps/student_app/firebase/functions ci
./tools/start-local.ps1 -BuildWeb
```

Wait for `All emulators ready` in `work/emulators.log`. If no demo accounts exist:

```powershell
node tools/seed-demo.cjs
```

For a separate browser tester, use `node tools/seed-demo.cjs --web-student` instead.

The seed command prints the current student code. It creates synthetic local accounts and uses actual admin provisioning callables. It never accepts a production project ID.

Save local emulator data before stopping:

```powershell
./tools/save-local.ps1
```

`start-local.ps1` imports `.emulator-data` when present and exports there on a normal shutdown. Don't run another emulator suite using the same ports at the same time.

## Try the connected workflow

1. Sign in to the admin portal. Create a teacher, assign a Grade 4–6 class, then add a student. Copy the issued personal passcode before closing the dialog. Imports are limited to 25 rows per minute; completed rows remain if a later row fails.
2. Sign in as the demo teacher. Open **Student App**, choose its class, and publish a text manuscript or upload a PDF/TXT. Classwork lessons/materials can also sync through **Sync Classwork lessons**.
3. Create and publish a quiz or Friday Boss assessment in Classwork. Set a future deadline and valid questions. Text-response activities are supported; file/photo submissions are not yet supported by the student classroom.
4. Sign in to the student test app using the official number and personal code. Read **Classroom → Teacher manuscripts** and **Teacher quizzes & activities**. Submit answers, then inspect the teacher's Submissions/Gradebook.
5. In the teacher **Student App** page, lock Chapter A. Student learning actions are rejected until it is unlocked. Prerequisites still apply after unlocking.
6. In an uncompleted game discovery, use the hint button. It removes a wrong choice, saves on the server and consumes one of three hints. The pool resets twelve hours after the first use; retries of the same server action do not consume twice.
7. Set a synthetic guardian contact and generate weekly previews in the teacher Student App page. Read the preview in the page. No SMTP transport is configured and no email is sent.

## Android artifacts

The latest physical-phone test APK is `../EduLearn-USB-test.apk`. It uses `127.0.0.1` through USB forwarding. With your authorized phone plugged in, run `./tools/connect-android.ps1` after reconnecting the cable or restarting the phone. Keep the laptop backend running. Updating with `adb install -r` preserves app data; avoid uninstalling if you want to keep the current anonymous device login.

The latest profile/classroom changes and validation are documented in `docs/classroom-profile-revision.md`. Teacher Stream announcements, supported Classwork and returned feedback share the existing teacher portal data. Refresh the teacher website after rebuilding.

The release build uses registered live Firebase configuration and Play Integrity. Live Authentication, Storage, Functions, App Check and billing remain unconfigured; this build is not a working live-school deployment.

The connected debug APK uses the Android emulator's `10.0.2.2` host to reach local Firebase. A physical phone needs USB port forwarding or a suitable debug host configuration; it cannot use your laptop's `127.0.0.1` directly.

Both builds currently use the existing Android **development signing key**. A school-owned signing identity and Play Integrity registration are required before distribution as a production release.

## Tests and limitations

See `COMPLETION-REPORT.md` for executed results and the research compliance matrix. These previews run on your laptop, not a public hosting service. Keep the server running while testing. No browser walkthrough is claimed: automated browser access was declined. Backend emulator checks and Flutter tests are separate evidence.
