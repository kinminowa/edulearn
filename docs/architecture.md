# EduLearn architecture

**Current connected pilot:** Android, teacher web, and admin web use the shared `edulearn_backend` package for Supabase Auth and RPC access. Transactional Postgres functions enforce class membership and grading; authenticated Edge Functions serve game actions, private lesson files, and staff administration. RLS-protected classroom revision events trigger refreshes. Firebase Hosting serves static portals; a separate public binary-only GitHub repository distributes APKs. See [pilot release](connected-pilot-release.md) for scope and remaining features. The architecture below documents the preserved Firebase baseline.

How the three apps, the two Cloud Functions codebases and the shared Firestore data fit together. Decisions about **who owns what** are in [adr/001-backend-ownership.md](adr/001-backend-ownership.md). Page-by-page descriptions of the websites are in [legacy/portal-readme.md](legacy/portal-readme.md).

## 1. Overview

```mermaid
flowchart LR
  subgraph Clients
    S[Student app<br/>apps/student_app]
    T[Teacher website<br/>apps/teacher_web]
    A[Admin website<br/>apps/admin_web]
  end
  subgraph Firebase["Firebase project (local: demo-edulearn · live: edulearn-students-6f82)"]
    AU[(Auth<br/>claims: role)]
    FS[(Firestore<br/>firebase/firestore.rules)]
    ST[(Storage<br/>firebase/storage.rules)]
    TP["teacher-portal functions<br/>TypeScript · firebase/functions"]
    EL["edulearn functions<br/>JavaScript · apps/student_app/firebase/functions"]
  end
  A -- "admin callables<br/>(teachers, classes, codes, roles)" --> TP
  A -- "roster callables<br/>(provision, update, passcodes)" --> EL
  T -- "reads/writes own docs" --> FS
  T -- "Student App page callables<br/>(lessons, quest plans, gates, reports)" --> EL
  T -- "regenerateClassCode, signOutEverywhere" --> TP
  S -- "all actions via callables<br/>(join, progress, activities, lessons)" --> EL
  S -- "reads own enrollment, progress, lessons" --> FS
  TP -- "triggers, nightly rollup, schedules" --> FS
  EL --> FS
  EL --> ST
  T --> ST
```

**Principle:** anything that grants access or value is done in a callable function, never as a direct client write. That covers accounts, roles, classes, codes, enrollment, rewards, grading and hints. The rules deny those writes, and `apps/student_app/firebase/functions/rules/` tests that they do.

## 2. Clients

| App | Stack | State / navigation | Talks to |
|---|---|---|---|
| `apps/teacher_web` | Flutter web (Android/iOS also build) | Riverpod 2, go_router 17 | Firestore directly (own documents), both function codebases |
| `apps/admin_web` | Flutter web | Riverpod 2, go_router | Both function codebases, Firestore reads |
| `apps/student_app` | Flutter (Android first; web for testing), WebView + Three.js 3D worlds | `ChangeNotifier` `StudentStore` | `edulearn` callables only; Firestore reads of its own records |
| `packages/edulearn_core` | Dart, no UI | — | Models, Manila dates, report/rewards math (teacher + admin) |
| `packages/edulearn_ui` | Flutter | — | Theme and shared widgets (teacher + admin) |

The student app does not use the shared packages yet. Its data shapes come from the `edulearn` callables.

Each app chooses between emulators and live Firebase at start-up. The teacher and admin websites use the emulators when the project ID starts with `demo-` or `USE_EMULATORS=true`. The student app does so with `--dart-define-from-file=firebase/emulator.defines.json`. Live builds require App Check (reCAPTCHA v3 on web, Play Integrity on Android).

## 3. Identity and roles

A user's role is decided by **two** records, and both must agree:

| Record | Written by | Checked by |
|---|---|---|
| Auth custom claim `role` (`admin` / `teacher`) | `createTeacherAccount`, `setAdminRole`, `tools/admin/make_admin.mjs` | `isAdmin()` in the rules; `teacher-portal` callables |
| `users/{uid}`: `role`, `active`, optional `admin: true` | the same functions; `joinStudent` for students (`role: 'student'`) | `isAdmin()`, `approvedTeacher()` in the rules; every `edulearn` callable |

- Disabling a teacher (`setTeacherStatus`) sets `users/{uid}.active = false` first, then disables the Auth account and revokes tokens. Access ends even while an old token is still valid.
- A teacher who is also an admin keeps `role: 'teacher'` plus `admin: true`, so their classes stay valid.
- **Students** sign in anonymously, then redeem a personal passcode (`joinStudent`). Their binding lives in `enrollments/{uid}`. A replacement passcode moves the same progress to a new device and revokes the old one.

## 4. Data model (Firestore)

### School structure and teacher data (`teacher-portal` + teacher website)

Every teacher-owned document carries `teacherId`; the rules only show a teacher their own.

| Collection | Written by | Purpose |
|---|---|---|
| `teachers/{uid}` (+ `notifications/`, `settings/preferences`) | functions (create); teacher (profile, preferences) | Profile, bell, settings |
| `admins/{uid}` | `setAdminRole`, `make_admin.mjs` | Admin profiles |
| `settings/school` | admin | School name, school year |
| `classes/{id}` (+ `dailyPerformance/`, `monthlyStats/`, `gradebook/`, `topics/`, `rewards/`) | `createClass` / `approveClassRequest` only; admin edits; teacher edits presentation fields | Official classes (grade, section, code) |
| `classCodes/{code}` | functions | Keeps official class codes unique |
| `classRequests/{id}` | approved teacher creates; admin decides via functions | "Request New Class" |
| `students/{id}` | `provisionStudentAccount`, `updateStudentRoster`; functions keep progress fields | Official roster |
| `classwork/{id}` (+ `private/` answer keys, `comments/`) | teacher; functions own the counters | Quests, quizzes, Friday Boss, lessons, materials |
| `submissions/{id}` | `submitStudentActivity` (student work), teacher (grading, paper grades) | To review, gradebook |
| `announcements/{id}` (+ `comments/`) | teacher | Stream |
| `attendance/{classId_date}` | teacher | Attendance |
| `pointAwards/`, `rewardRequests/` | teacher; student requests | Rewards |
| `conversations/{id}` (+ `messages/`) | teacher; student messages | Messages |
| `calendarEvents/`, `reminders/` | teacher | Calendar, push reminders |
| `activity/`, `missingWork/` | functions | Dashboard feeds |

### Student app (`edulearn`)

| Path | Written by | Purpose |
|---|---|---|
| `users/{uid}` | functions | Role and active flag (see §3) |
| `enrollments/{studentUid}` | `joinStudent` | Device ↔ roster binding |
| `studentInvites/{hash}`, `studentPasscodeReservations/`, `studentNumbers/{hash}` | functions | Passcodes and school-wide unique student numbers (server-only) |
| `classes/{id}/students/{sha256(number)}` | functions | Student-app record, linked to `students/{id}` by `legacyStudentId` |
| `…/students/{id}/progress/state` | `studentAction` | Full game state (XP, coins, journey, hints) |
| `…/students/{id}/activity/{actionId}` | `studentAction` | Validated game events, which also give replay protection |
| `…/students/{id}/lessonReads/`, `questCatalog/pinned`, `questArchives/` | functions | Lesson opens; the quest catalog pinned per student |
| `classes/{id}/lessons/{lessonId}` | teacher via callables | Manuscripts (text/PDF), read by students when published |
| `classes/{id}/questPlans/current`, `classes/{id}/chapterGates/{venue}` | teacher via callables | Teacher quest edits; chapter locks |
| `guardianReports/{id}` | functions | Weekly guardian report previews (no email is sent) |
| `rateLimits/{uid_op}` | functions | Per-user request limits |

### Storage

- `lessons/`, `class-covers/`, `reports/`, `stream/`, `profile-photos/` under the teacher's uid (teacher website uploads).
- `classes/{classId}/lessons/{lessonId}/source`: private manuscript files. Only callables read or write them.

## 5. Cloud Functions

All callables run in `asia-southeast1`, and schedules use Asia/Manila. `edulearn` callables enforce App Check outside the emulator.

### `teacher-portal` (TypeScript, `firebase/functions`)

| Function | Kind | Purpose |
|---|---|---|
| `createTeacherAccount`, `teacherPasswordLink`, `setTeacherStatus`, `setAdminRole` | admin callables | Staff accounts and roles |
| `createClass`, `approveClassRequest`, `declineClassRequest` | admin callables | Official classes with reserved codes |
| `regenerateClassCode` | admin or the class's teacher | New class code |
| `signOutEverywhere` | teacher callable | Settings → Sign out of all devices |
| `onSubmissionWritten`, `onClassworkWritten`, `onStudentWritten`, `onAnnouncementCreated` | Firestore triggers | Counters, activity feed, notifications |
| `onAnnouncementComment`, `onClassworkComment`, `onConversationMessage`, `onRewardRequest` | Firestore triggers | Comment counts, chat previews, notices |
| `onClassReassigned` | Firestore trigger | Moves a class's data to its new teacher |
| `deliverReminder` | Firestore trigger | FCM push to the student's devices |
| `nightlyRollup` (9 PM), `publishScheduledClasswork` (hourly), `publishScheduledPosts` (5 min) | schedules | Reports, progress, scheduled publishing |

### `edulearn` (JavaScript, `apps/student_app/firebase/functions`)

| Function | Caller | Purpose |
|---|---|---|
| `provisionStudentAccount`, `updateStudentRoster`, `importClassRoster`, `issueStudentCode` | admin; the class teacher for codes and imports | Roster entries and personal passcodes |
| `joinStudent` | student | Redeem a passcode; create the enrollment |
| `getStudentQuestTrack`, `studentAction` | student | Pinned quest catalog without answer keys; validated game actions |
| `listStudentActivities`, `getStudentClassroom`, `beginStudentActivity`, `submitStudentActivity` | student | Classroom quizzes and activities, graded on the server |
| `getLessonFile`, `recordLessonRead` | student | Read manuscripts |
| `beginLessonUpload`, `uploadLessonFile`, `publishLesson`, `publishTextLesson`, `syncTeacherLesson` | teacher | Publish manuscripts (also synced from Classwork) |
| `getClassQuestPlan`, `publishClassQuestPlan`, `setChapterGate` | teacher | Quest edits and chapter locks |
| `teacherStudentOverview` | teacher | Live game progress per student |
| `setGuardianContact`, `previewGuardianReports`, `weeklyGuardianReports` (Friday 6 PM) | teacher; schedule | Guardian report previews |

## 6. Security rules

- **One deployed file:** `firebase/firestore.rules`. It's generated by `python tools/merge-rules.py` from `firebase/teacher-portal.source.rules` and `apps/student_app/firebase/student-access.source.rules`, and `--check` fails if it is stale. A copy is written to `apps/student_app/firebase/enrollment.firestore.rules`.
- **Patches the generator applies to the portal rules:** admin and teacher checks also require an active `users/{uid}` record; teacher profiles and roster entries can't be created by clients; class requests need an approved teacher.
- **Tests:** `npm run test:rules` in `apps/student_app/firebase/functions` (cross-role access), plus the emulator integration suite in `integration/`.

## 7. Local vs live

| | Local | Live |
|---|---|---|
| Project | `demo-edulearn` (`.firebaserc` default) | `edulearn-students-6f82` (`firebase use live`) |
| Services | Auth, Firestore, Functions, Storage emulators | Needs Blaze, Auth providers, Storage bucket, App Check: **not set up yet** |
| Scheduled functions | Not run by the emulators | Run on schedule |
| Email / push | Guardian reports are previews only; FCM not exercised | SMTP not implemented; FCM delivery not verified |
