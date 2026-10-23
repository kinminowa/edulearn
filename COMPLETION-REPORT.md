# EduLearn implementation and verification

**24 October update:** A connected classroom pilot is published at https://edulearn-students-6f82.web.app/ with teacher/admin portals and signed Android APK downloads. It uses Supabase and static Firebase Hosting with no billing upgrade. See [release scope, validation, and remaining acceptance](docs/connected-pilot-release.md). The report below describes the earlier Firebase emulator baseline.

Date: 22 October 2026, Asia/Manila. **The system is ready for local emulator testing, not a completed production deployment.** The user requested free testing after the live project was found to have billing disabled. No billing account was enabled and no real student data was used.

## Components and source preservation

- Current teacher/admin upstream: `423001517-cyber/Edulearn_Teacher_Demo_Final_Complete-Pages`.
- Existing student code, assets, Android project and tests were found in the earlier local EduLearn workspace and copied into `apps/student_app`. They were extended rather than rebuilt.
- Existing local teacher/student integration was merged into the newer teacher portal; outdated route/provider files were replaced with their current upstream versions, retaining the student integration.
- All three Flutter apps are members of one Dart workspace. Both Function codebases use one authoritative Firestore/Storage policy and the same `demo-edulearn` project during testing.
- The Claude artifact URL could not be read. A precise visual match to that reference is **Blocked**. Existing portal layouts, green styling, components and navigation were preserved; no claim of inspecting that artifact is made.
- Research source: the unnumbered local Markdown paper named `EduLearn_ A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4,5, and 6 in Philippine Cultural College.md`. Multiple copies exist; the unnumbered paper supplied the requirements used here. No missing curriculum was invented.

## Admin portal

**Complete and verified (automated local tests):** server-provisioned teacher accounts, active role records, class creation, student roster provisioning, six-character personal passcodes, normalized duplicate prevention and official roster names on enrollment. Teacher disabling updates both Authentication and backend role records. Class reassignment updates class-scoped student/lesson ownership and invalidates stale enrollment access.

**Implemented but not fully verified:** existing school dashboard, class-code management, teacher reset links, class requests, school reports, roster import UI, responsive portal layouts and settings. Flutter tests/builds pass; a browser walkthrough was not run.

Roster edits now call a trusted endpoint. Class moves preserve the authoritative progress snapshot and revoke the old enrollment. The new class must issue a replacement personal code. Historical activity events and old assignment submissions remain in their original class. Official student numbers are immutable after issuance. CSV imports are capped at 25 rows per minute and are incremental, not all-or-nothing: inspect the roster after a partial error before retrying. Individual provisioning rejects duplicates transactionally.

## Teacher portal

**Complete and verified (local backend integration):** approved teacher access, owned-class isolation, roster links, personal enrollment codes, text/PDF manuscript publication, private file retrieval, Classwork-to-manuscript synchronization, student progress listeners, teacher-visible scored submissions, and manual chapter locks enforced by the server.

The Student App page now includes chapter gates, guardian contact configuration, and weekly report previews. The app preserves its existing Classwork, Gradebook, Attendance, Reports, Rewards, Messages and Settings pages.

**Implemented but not fully verified:** all teacher-facing forms and browser interactions, full responsive behavior, push reminder delivery, and report exports on every platform. Existing aggregate statistics may depend on the nightly rollup; game summaries and submissions have live listeners. Assignment performance and game completion are deliberately separate metrics.

## Student app

**Complete and verified (automated local tests):** roster-bound login, official names, enrollment recovery with replacement codes, private teacher text/PDF lessons, authoritative progress and character choice, replay-safe rewards, live teacher summaries, current-day prerequisites, chapter-lock rejection, three server-validated hints, twelve-hour refill logic and save persistence.

Added **Teacher quizzes & activities** to Classroom. Published quizzes/Friday Boss assessments expose questions without answer keys. Server-side grading writes real teacher-visible submissions. Text-response activities enter the teacher review queue. Duplicate submissions return the saved result. Deadline/time-limit checks run on the server. *Updated 23 October 2026:* auto-graded quizzes and Friday Boss now allow retakes up to the teacher's **Attempts** setting (before the due date); the gradebook keeps the highest score and every attempt is kept in the submission history. Teachers can **Reopen an attempt** (Student App page) for a stuck attempt or one extra try. Complete and verified for the backend workflow (`integration/retakes.test.js`); the student and teacher UI is not yet browser- or device-verified. Text activities remain single-submission.

**Implemented but not fully verified:** the new student quiz UI on Android/browser, complete 3D game playthrough, all accessibility interactions and device-specific media behavior. Existing Gabay bilingual vocabulary/audio and character assets were preserved and their Flutter tests pass.

**Blocked:** complete Grade 4–6 curriculum/world coverage. Existing content defines 25 quest-map stages, but only the provided playable venue/world is available. Missing worlds, approved lesson content and translations must be supplied and reviewed. File/photo activity submissions are **Not implemented** in the new student classroom. A purchasable cosmetic inventory/shop is **Not implemented**; existing coin/collectible grants and character selection remain available. The scheduled student push-notification delivery workflow is **Not implemented** end-to-end.

## Firebase and synchronization

**Complete and verified (emulators):** Authentication, Firestore, Storage and both Functions codebases; role/enrollment write denial; class isolation; upload/read restrictions; student progress and teacher summary updates; private answer-key protection; duplicate-submission protection; class moves and disabled-teacher denial.

The current portal policy and student policy are generated by `tools/merge-rules.py`; deploy from the workspace root, not from an old standalone portal. `studentNumbers`, invites, attempts, progress actions and role data are server-managed. No service-account key was added to source.

**Blocked (live services):** project `edulearn-students-6f82` reports `billingEnabled: false`, Authentication configuration was absent, and no Storage bucket was listed at inspection. Functions/Storage activation, App Check, trusted production role bootstrap, signing identity, and actual live connectivity remain unverified. No live rules or backend deployment was performed during this task.

## Tests actually executed

| Check | Result |
|---|---|
| Shared Flutter models/math | Complete and verified — 34 tests passed |
| Admin Flutter tests | Complete and verified — 10 tests passed |
| Teacher Flutter tests | Complete and verified — 28 tests passed after integration fixes |
| Student Flutter tests | Complete and verified — 34 tests passed |
| Teacher Functions unit tests | Complete and verified — 7 tests passed |
| Student Functions unit tests | Complete and verified — 8 tests passed, including grading, hints and report formatting |
| Admin roster/passcode integration | Complete and verified — 1 scenario passed |
| Enrollment/rewards/files/recovery integration | Complete and verified — 1 scenario passed |
| Teacher PDF/progress/listener integration | Complete and verified — 1 scenario passed |
| Full admin → teacher → student quiz/gates/hints/reports/move scenario | Complete and verified — 1 scenario passed |
| Revoked admin with a stale admin token | Complete and verified — callable access and Firestore reads denied |
| Flutter static analysis | No analyzer errors; style/deprecation notices and fake-SDK test warnings remain |
| TypeScript backend compilation | Complete and verified |
| All three debug web builds | Complete and verified; final artifact checks are recorded separately |
| Browser login/responsiveness walkthrough | Blocked — browser access was declined; not counted as passed |
| Live Firebase end-to-end workflows | Blocked — live services unconfigured; no billing enabled |
| Android installation/launch | Complete and verified — final debug and release installed; release login screen observed; fresh debug enrollment, character save and restart restored learner home |

Initial emulator integration attempts failed when simultaneous emulator suites shared a temporary Storage directory. The suites were isolated and the tests rerun successfully. The first release build failed Android network-security lint; explicit `includeSubdomains` attributes fixed it. Teacher integration initially had stale routes/providers and a test-label mismatch; these were resolved before the passing runs.

Native testing also found and fixed two integration defects: Android requires a syntax-valid emulator API-key placeholder, and a newly created enrollment must not be revoked based on an empty initial Firestore cache snapshot. A fresh enrollment with the patched APK reached character selection without the false revocation, and an earlier enrolled learner saved a character and reached home. A `model_viewer_plus` disposal warning was observed during the earlier revocation test; rapid-navigation/3D lifecycle QA remains incomplete. Low-memory emulator starts were unstable, so native testing used a 3 GB emulator after boot settled.

Evidence logs are under `work/` (ignored by Git). The final artifact record is `ARTIFACT-VERIFICATION.json`.

## Guardian reports and notifications

**Complete and verified for local previews:** authorized guardian-contact configuration, weekly report construction, Manila week boundaries, duplicate-preview prevention, and teacher-visible report previews. Summaries use recorded progress and attendance and identify game progress separately from grades.

**Not implemented:** SMTP/email provider delivery. No messages were sent, no SMTP credentials were requested, and a preview is explicitly marked `preview`, not `sent`. Friday 6 PM Manila scheduling is defined but is **Implemented but not fully verified**; scheduled invocation is not exercised by the current emulator suite. FCM reminder infrastructure exists in the teacher backend but native student push registration/delivery is not verified.

## Local addresses, tester accounts and Android

See `START_HERE.md` (Option B; originally `START-LOCAL.md`, now in `docs/legacy/`) for the local URLs, local-only admin/teacher password, seed procedure, current student code location, restart and save commands. These are laptop-local previews, **not public deployed URLs**.

- Release APK: `apps/student_app/build/app/outputs/flutter-apk/app-release.apk`.
- Connected debug APK: `apps/student_app/build/app/outputs/flutter-apk/app-debug.apk` (only claim available when present in the artifact record).
- Both use the existing development signing identity. School-owned production signing and Play Integrity are **Blocked** pending setup.
- The release build targets registered live Firebase, whose services remain unconfigured. For the free local backend use the connected debug build or student web preview.

For Android emulator installation: `adb install -r PATH_TO_APK`, then launch package `ph.edulearn.edulearn`. The connected debug APK reaches the host through `10.0.2.2`. A physical phone needs a debug host/USB forwarding setup; its own localhost is not the laptop.

## Research requirements matrix

| Requirement | Verified implementation status |
|---|---|
| Grades 4–6 school scope, Araling Panlipunan | Implemented but not fully verified — grade validation and existing content preserved; complete approved curriculum missing |
| Admin roster, class codes, account management | Implemented but not fully verified — core account/class/passcode backend verified; browser flows not walked |
| Unique six-character student passcode | Complete and verified — new admin provisioning; legacy longer replacement codes remain supported |
| Duplicate-account prevention | Complete and verified for trusted provisioning; official numbers remain immutable |
| Teacher lesson/manuscript management | Complete and verified for text/PDF/TXT backend workflow; other upload types are not delivered to students |
| Teacher real-time student progress | Complete and verified in emulator listener test |
| Teacher quiz/Friday assessment to student submission | Complete and verified for backend workflow; new native UI not fully verified |
| Quest prerequisites and authoritative rewards | Complete and verified in available content |
| Manual chapter locks | Complete and verified for server enforcement |
| All chapters/worlds and approved Grade 5–6 content | Blocked — unavailable approved curriculum/assets |
| Three hints with twelve-hour reset | Complete and verified for server state/timing/replay protection; native button walkthrough not fully verified |
| Auto-save, character state and continuation | Complete and verified via server/store/recovery tests |
| Coin/collectible grants | Complete and verified for provided reward definitions |
| Purchasable inventory/cosmetic customization | Not implemented beyond existing character selection and collectibles |
| Gabay bilingual scaffolding/audio | Implemented but not fully verified — existing module tests pass; full approved vocabulary coverage missing |
| Teacher attendance and performance reporting | Implemented but not fully verified — existing portal and rollup unit tests; complete school workflow untested |
| Weekly guardian reports | Implemented but not fully verified — local previews verified, scheduled delivery unverified |
| SMTP/email delivery and student push notifications | Not implemented end-to-end |
| Cloud synchronization across internet-connected devices | Blocked — emulator synchronization verified, live services unconfigured |
| Public web deployment | Blocked for a working live platform; local servers supplied for free testing |
| Release APK | Built; exact final verification recorded in `ARTIFACT-VERIFICATION.json` |

The original definition of done has **not** been met: production services, public deployments, complete curriculum/assets, production signing, email delivery and a full device/browser acceptance run remain outstanding.
