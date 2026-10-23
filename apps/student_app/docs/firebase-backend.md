# Firebase student backend

Teacher integration is now implemented locally; see `teacher-integration.md` for
the shared emulator setup, combined rules and new teacher Student App page. The
teacher pilot class endpoint is now `createLearningClass` to avoid colliding with
the separate teacher repository's existing admin-only `createClass` endpoint.

## Provisioned project and deployment state

Firebase project: `edulearn-students-6f82` (EduLearn Student App).
Console: https://console.firebase.google.com/project/edulearn-students-6f82/overview

Android application `ph.edulearn.edulearn` and a web preview application are registered. Public client configuration is in `lib/core/registered_firebase_options.dart` and the JSON files under `firebase/`. No private keys or service-account credentials belong in the app.

The default Firestore database was created in `asia-southeast1` on the free tier. The enrollment Firestore rules have been compiled and deployed to that project. Cloud Functions and the Storage bucket have **not** been deployed/provisioned: Firebase requires Blaze billing for these services. No billing account has been attached. The public Identity Platform authentication initialization endpoint also returned `BILLING_NOT_ENABLED`; Authentication providers are not yet activated. Firebase App Check registration is still required for live app calls. Project registration does not mean the production backend is live.

Finish live setup in this order:

1. Open Firebase Authentication and initialize Firebase Auth; enable Anonymous (students) and Email/Password (teachers/admin). The public Identity Platform initialization API requires billing; the Firebase console can also guide standard Firebase Auth setup.
2. The owner must approve and complete any Blaze billing upgrade. Provision the default Cloud Storage bucket in the same region. The registered bucket name is `edulearn-students-6f82.firebasestorage.app`; registration alone does not create the bucket.
3. Register Android App Check with Play Integrity and the actual signing certificate. For web preview, register reCAPTCHA v3 and supply `FIREBASE_RECAPTCHA_SITE_KEY` in `firebase/web.defines.json`. Do not disable enforcement as a workaround.
4. From the project root: `firebase deploy --only functions,firestore,storage --project edulearn-students-6f82`. Backend functions enforce App Check outside the emulator. `firebase/functions/scripts/configure-project.js` can enable APIs/configure providers after the console initialization; it does not attach billing.
5. Create the first admin's Firebase Auth account, then run `node firebase/functions/scripts/bootstrap-admin.js edulearn-students-6f82 AUTH_UID` using the project owner's Application Default Credentials. The script validates the Auth UID before setting a server-only admin role. Never grant roles from student code.
6. Build/run the Android app normally; it uses its registered project by default. Register iOS separately before using it; no iOS app registration is invented here.

## Local connected development

Install backend dependencies: `npm --prefix firebase/functions ci`.

Start from the app root (Java 21 or newer):

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
$env:FUNCTIONS_DISCOVERY_TIMEOUT='60'
node firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js emulators:start --project demo-edulearn --only auth,functions,firestore,storage --import firebase/emulator-data --export-on-exit firebase/emulator-data
```

Omit `--import` on the first run if no export exists. Emulator UI: http://127.0.0.1:4000. The `demo-` project ID prevents accidentally calling production services.

For an optional synthetic class/student fixture, run `node firebase/functions/scripts/seed-emulator.js`. It refuses real project IDs and saves a local `firebase/emulator-qa.json` containing the test student number/code. This is a development fixture, not a real teacher/student account.

Android emulator:

```powershell
flutter run --dart-define-from-file=firebase/emulator.defines.json
```

Web connected development (debug):

```powershell
flutter run -d chrome --dart-define-from-file=firebase/emulator.defines.json --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1
```

Release builds refuse emulator connections. The former device-only sample remains an explicit development mode: `flutter run --dart-define=LOCAL_PREVIEW=true`. It never reads/writes cloud student progress and is not the default application.

## Enrollment and recovery contract

All functions run in `asia-southeast1`. Use Firebase callable SDKs so Auth and App Check tokens are included.

| Callable | Authorized caller | Input/result |
| --- | --- | --- |
| `issueTeacherCode` | Active admin | `{email}` → code, seven-day expiry |
| `acceptTeacherCode` | Auth user with matching verified email | `{code}` → approved teacher role |
| `createClass` | Active teacher | `{name}` → `classId` |
| `issueStudentCode` | Owning active teacher | `{classId, studentNumber}` → individual code |
| `joinStudent` | Authenticated student installation | `{name, studentNumber, code}` → enrollment |
| `studentAction` | Active enrolled student | `{actionId, action, payload}` → authoritative state/result |
| `teacherStudentOverview` | Owning active teacher | `{classId, afterStudentId?}` → up to 50 pupils and cursor |

Students initially receive a persistent anonymous Firebase Auth session, then redeem a personal, single-use enrollment code. A student number alone is not a credential. Codes contain 96 bits of randomness, are stored only as SHA-256 hashes, expire after seven days and are bound to a specific roster entry/class/teacher. Number matching trims whitespace and ignores case. Both the number and code must match. Join attempts are rate limited; App Check is required in production.

The student's Auth session persists between launches. Signing out, clearing application data or reinstalling may lose that installation identity. The teacher can issue a fresh code for the same class/student number: joining on the new installation transfers access to the same roster/progress record and revokes the old installation. New codes invalidate older codes. Do not describe this as password-based or permanent-account recovery. Shared-device switching requires a fresh code when the former anonymous session is lost.

Concurrent joins consume the code transactionally. A repeated request from the same UID is idempotent while the invite is valid. A UID cannot silently switch to a different student roster entry; it must sign out first. Teacher/admin users cannot enroll as students.

## Teacher-visible data model

```text
users/{uid}                              server-managed role and active flag
teacherInvites/{sha256(code)}             private admin-issued approval
studentInvites/{sha256(code)}             private roster-bound enrollment code
enrollments/{studentAuthUid}              server-managed access binding
classes/{classId}                         teacherId, name, active
  students/{sha256(normalizedNumber)}     number, name, uid, summary, lastActiveAt
    progress/state                       complete student snapshot
    activity/{actionId}                   server-validated game events/results
    lessonReads/{lessonId}                last opened timestamp (not proof of comprehension)
  lessons/{lessonId}                      draft or published lesson metadata/body
rateLimits/{uid_operation}               private request counters
```

Teachers can subscribe to their class roster to view `summary` values (XP, coins, collectibles, discoveries, current day, completed days, selected character). Detailed game state, reward claims, transitions and activity history are under that roster entry. Teacher access is restricted to owned classes. Students cannot list classmates or read invites. Role/enrollment/progress documents reject direct client writes.

The future dashboard can use `lib/core/teacher_gateway.dart` as a reference adapter, or call the same endpoints from a JavaScript Firebase SDK. No teacher/admin dashboard UI was added to the student app.

## Manuscript upload and reading

Teachers can publish text directly with `publishTextLesson({classId,title,body})`. For attachments:

1. `beginLessonUpload({classId,title,contentType})` creates a private draft and returns `lessonId`.
2. `uploadLessonFile({classId,lessonId,base64})` validates ownership, size, encoding and file type, then saves the private object using the Admin SDK.
3. `publishLesson({classId,lessonId})` verifies the uploaded object and publishes metadata.

Accepted files: PDF or UTF-8 plain text, at most 10 MB. File bytes travel through authenticated callable functions; direct client Storage reads/writes are denied. No persistent public download URL is generated. Published files are immutable. A revised attachment should use a new draft. Draft cleanup/version management can be added with the teacher dashboard.

The student's **Manuscript · Teacher lessons** button queries only published lessons for its own class. Text is readable in-app; PDFs use the in-app PDF viewer. `getLessonFile({lessonId})` validates current enrollment and fetches private bytes. `recordLessonRead` records opening separately from game XP. Drafts and other classes' files are inaccessible. Lesson reading does not automatically award game rewards or change the original curriculum.

## Game preservation, async saves and integrity

The Blender worlds, movement, character assets, interaction positions and curriculum content are unchanged. Backend content copies are generated from the same curriculum/reward JSON by `npm --prefix firebase/functions run sync:content`, also run before deployment.

Cloud saves submit **actions**, never replacement XP/progress snapshots. The server checks answers, prerequisites and pending travel, computes rewards and updates both the student snapshot and teacher summary in one Firestore transaction. `actionId` provides replay protection; a transport retry reuses it. Incorrect answers and replayed rewards cannot duplicate XP. The Flutter store applies a server response only after a successful call; failed calls do not fall back to local rewards.

Online connectivity is required for cloud enrollment and progress commits. There is no silent offline-write queue. Existing local sample progress is not auto-imported into a real pupil account, and real accounts do not inherit unverified demo XP. This validates progression and rewards; it is not a claim of complete anti-cheat or server-authoritative 3D movement.

## Verification

Run `flutter analyze lib test`, `flutter test`, and `npm --prefix firebase/functions test`. With the emulator suite running: `npm --prefix firebase/functions run test:integration`.

The integration test exercises admin → verified teacher → class → student code → enrollment; mismatched/reused code rejection; denied raw progress/role writes; correct-answer replay; teacher summaries and tenant isolation; teacher text/file publication; private lesson reads; replacement-code recovery; and class revocation. Test fixtures contain synthetic data only. They never seed the real project.

Both web and Android debug builds compile. The new native binary has not had a device playthrough. The in-app browser smoke check reached the actual Firebase enrollment form and callable join, but its direct Firestore WebChannel connection timed out; browser enrollment/lesson navigation is not claimed as verified. Emulator-only web configuration now enables long polling for embedded browser/proxy compatibility. The Node Firebase SDK integration tests and Flutter widget/state tests are the verified runtime checks.
