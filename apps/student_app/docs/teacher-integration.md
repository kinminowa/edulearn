# Teacher ↔ student integration

Two separate codebases are connected locally to Firebase project `demo-edulearn`.
The teacher clone is `../../work/teacher-integration-review`, on local branch
`feature/student-backend-integration`, based on upstream commit
`84898914a78f8a24f1a670125bf21a457088bec1`. No remote changes or live deployments
have been made. Production service activation, App Check registration and billing
approval remain pending as described in `firebase-backend.md`.

## Backend ownership

This student repository owns the combined Firestore/Storage rules, indexes and
student API. The reviewed teacher-rule source and student source are retained in
`firebase/teacher-portal.source.rules` and `firebase/student-access.source.rules`.
`tools/prepare_teacher_contract.py` regenerates the combined policy and its mirror
in the teacher clone. Do not deploy independent, older portal rules on top.

The teacher's existing `createClass` remains an admin callable. The student pilot
uses `createLearningClass` for approved teachers, avoiding a name collision between
the two Function codebases. The local shared backend runs both sets of functions;
scheduled functions are not run by this emulator setup.

## Shared records

- `classes/{classId}` keeps the existing teacher ID. Both legacy `status: active`
  classes and student `active: true` classes work; archived/inactive classes deny
  student activity.
- The existing teacher roster is `students/{legacyStudentId}`. The student binding
  is `classes/{classId}/students/{sha256(normalizedStudentNumber)}`, with
  `legacyStudentId` linking the same pupil. Duplicate numbers within one class are
  rejected during import; no device progress is reset by reimporting.
- Validated game actions update the class-scoped summary and mirror `gameSummary`
  and `lastGameActiveAt` into the teacher roster. Existing `questProgress`, grades,
  attendance and scores are preserved; they do not mean game completion.
- Approved teachers are server-managed `users/{uid}` records plus the teacher UI
  profile in `teachers/{uid}`. Browser registration cannot grant approval.
- Student manuscripts remain private `classes/{classId}/lessons/{lessonId}` records.

## Teacher features

The **Student App** sidebar page supports class selection/creation, existing roster
import, personal enrollment-code issue/reissue, live game stage/completion/XP/coin/
collectible/activity display, PDF/TXT upload, text publishing, and Classwork sync.

With `STUDENT_APP_CONNECTED=true`, the existing Classwork repository syncs lesson
and material publishing, edits, status changes and deletions. A saved Classwork
item is not rolled back if sync fails; the UI reports that the save succeeded and
directs the teacher to retry from **Sync Classwork lessons**. That retry also
archives manuscripts whose source was deleted elsewhere in the portal.

Only whole-class published lessons/materials are synced. Individually assigned
work, arbitrary URLs, videos, other file types and files over 10 MB are not copied.
The UI reports skipped attachments. PDF bytes and UTF-8 text are copied from the
teacher's validated owner paths to private class storage without public tokens.
Downloads and lesson-open events recheck current source publication, ownership and
enrollment, so unpublishing blocks access before metadata sync has finished.
Scheduled lessons require manual sync after publication in this initial version.

## Run and verify

1. Install student Function dependencies with `npm ci --prefix firebase/functions`.
2. In the teacher clone run `flutter pub get`, then
   `npm ci --prefix firebase/functions` and `npm run build --prefix firebase/functions`.
3. Here run `tools/start-shared-backend.ps1 -TeacherRepo PATH_TO_TEACHER_CLONE`.
4. Run `node firebase/functions/scripts/seed-emulator.js`. Only synthetic local
   accounts are created; the output and ignored `firebase/emulator-qa.json` contain
   the teacher login and student number/code. Never use real pupil data here.
5. Run the teacher web app with `--dart-define=STUDENT_APP_CONNECTED=true`.
6. Run this student app with `--dart-define-from-file=firebase/emulator.defines.json`;
   for web add `--dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1`.
   Device-only tester mode remains available but cannot be monitored by teachers.

Project owners can approve an existing enabled, verified teacher Auth user with
`node firebase/functions/scripts/approve-teacher.js PROJECT_ID AUTH_UID` using
trusted credentials. No admin dashboard is necessary for that controlled pilot.

Integration tests: `node --test firebase/functions/integration/*.test.js` while
the shared emulators run. Teacher UI tests are in
`apps/teacher_web/test/student_app_test.dart` and `routes_test.dart` in its repo.
These cover PDF delivery, lesson reading, Level 1 completion → Level 2 arrival,
live teacher subscription, roster import/reissue, class isolation, unpublished
content rejection and preservation of assignment grades. They are backend/Flutter
tests, not a claim of a complete native game playthrough or production rollout.
