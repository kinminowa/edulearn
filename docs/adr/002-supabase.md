# ADR 002 - Supabase migration

Status: Classroom pilot published on 24 October 2026 under the user's deployment request. Full migration acceptance remains in progress. See [pilot scope and evidence](../connected-pilot-release.md).

## Scope and environments

Use Supabase Auth, Postgres, private Storage and Edge Functions. Keeping Firebase
Functions would retain the billing blocker. Work is isolated on
`supabase-migration`; the baseline Firebase implementation stays operational until
the acceptance contract in `docs/supabase-migration-acceptance.md` passes.

The user confirmed that **"kinminowa's Project"** (ref
`lxehcxtccgjlhzovsuzz`) is **development-only**. Applying migrations and synthetic
test data to this project is authorized. It is not the school's production project;
production will use a separate project later. Keep the hosted database password,
access token and service_role key out of every file, commit and log.
Its client URL/key live
only in ignored `supabase/client.local.json`. No database password, personal access
token, or service key belongs in client configuration. Following user-authorized CLI
sign-in and project linking, migrations 001-005 and the authenticated student API
have been deployed. All hosted workflow test accounts/data were synthetic and
removed afterwards. This is not a claim of production acceptance or a complete
three-app migration; the publishable key alone cannot administer the project.

The acceptance contract identifies existing Firebase data as synthetic; no live
student-data importer is planned. Do not delete the Firebase data or configuration
until acceptance. Real student use requires the school's consent decision.

## Authorization and server logic

`profiles` is the live authorization source, with role, active status and optional
admin capability. Auth `app_metadata.role` mirrors server-approved staff roles.
Never use editable `user_metadata` for authorization. A stale staff JWT alone must
not confer access. Anonymous Auth users may join only by a server-verified invitation;
anonymous Auth users still use Postgres role `authenticated`, not `anon`.

Use transactional Postgres RPCs for class creation, enrollment, code consumption,
grading, reward idempotency and class reassignment. Auth administration and external
I/O use Edge Functions. All definer functions have an empty search path and explicit
grants. Private helpers and invitation hashes are outside the exposed schema.
Rejected join attempts return structured errors rather than raising exceptions,
so their rate-limit increments commit. Never silently downgrade to client grading
or direct progress writes to make the migration easier.

Realtime is added only after per-table RLS passes. Do not publish answer keys,
invitation hashes, rate limits or private curriculum snapshots. Local SQL tests use
embedded Postgres; they do not substitute for hosted Auth, Storage or Realtime
acceptance. Full local Supabase integration requires CLI + Docker (Docker is not
currently available), or the separate hosted development project.

## Collection mapping

This is the target inventory, not a claim that all tables are implemented.

| Firebase collection/path | Supabase target | Key columns | RLS policy / mutation summary |
| --- | --- | --- | --- |
| users, teachers, admins | profiles, staff_preferences, staff_notifications; auth.users | user_id PK/FK auth.users, role, active, admin; preferences(user_id,id); notifications(id,user_id) | Self/active admin profile read, server role writes; active owner preference writes and notification read-status only. |
| teachers/{id}/settings | staff_preferences | (user_id,id) PK | Active owner reads/writes preferences document with field validation. |
| teachers/{id}/notifications | staff_notifications | id PK, user_id FK, read | Active owner reads/marks read; server creates. |
| settings/school | school_settings | id PK | Authenticated reads; active admin writes school document only. |
| classes; classCodes | classes (unique class_code) | id PK, teacher_id FK, class_code UNIQUE | Active admin/owner or valid enrolled student reads; server writes; teacher presentation changes through scoped RPC. No code directory access. |
| students; studentNumbers; classes/{id}/students | roster (unique school-wide student_number) | id PK, class_id FK, student_number UNIQUE, auth_user_id UNIQUE | Active admin/owning teacher or bound student reads; server-only writes; no school-wide number directory. |
| enrollments | enrollments | user_id PK, (student_id,class_id) FK, active | Self/active admin/owning teacher reads; server writes only. |
| studentInvites; studentPasscodeReservations | private.student_invites (unique code reservation) | code_hash PK, reservation_hash UNIQUE, student_id FK, class_id, expires_at | Default deny, no client grants; private provisioning/join helpers only. |
| rateLimits | private.rate_limits | key PK, started_at, count | Default deny; private limiter only. |
| classes/{id}/students/{id}/progress | student_progress | student_id PK/FK, state, revision | Active owner/admin or bound student reads; progress engine writes only. |
| classes/{id}/students/{id}/activity | student_activity | (student_id,action_id) PK, payload | Active owner/admin or bound student reads; server appends only. |
| classes/{id}/students/{id}/lessonReads | lesson_reads | (student_id,lesson_id) PK, read_at | Active owner/admin or bound student reads; server records opens. |
| classes/{c}/students/{s}/questCatalog/pinned; classes/{c}/students/{s}/questArchives/{trackId} | private.quest_catalogs, private.quest_archives, private.action_receipts | quest_catalogs(student_id PK,track_id,catalog); quest_archives(student_id,track_id PK,state); action_receipts(student_id,action_id PK) | Default deny; sanitized quest RPC only; no raw client catalog/archive access. |
| classes/{id}/lessons | lessons | id PK, class_id FK, status, storage_path | Active owner reads; bound same-class student reads published only; server writes. |
| classes/{id}/chapterGates | chapter_gates | (class_id,venue_id) PK, unlocked | Active admin/owner or enrolled student reads; server writes. |
| classes/{id}/dailyPerformance | daily_performance | (class_id,day) PK, metrics | Active owner/admin reads; server writes. |
| classes/{id}/monthlyStats | monthly_stats | (class_id,month) PK, metrics | Active owner/admin reads; server writes. |
| classes/{id}/gradebook | gradebook_settings | (class_id,id) PK, settings | Active owner/admin reads; owner validated settings writes. |
| classes/{id}/topics | class_topics | id PK, class_id FK, position | Active owner/admin reads; owner validated CRUD. |
| classes/{id}/rewards | reward_settings | class_id PK, points, level_size, badges, shop | Active owner/admin reads; owner settings writes preserving rule bounds. |
| classwork; classwork/{id}/private/{docId} | classwork; private.classwork_questions | classwork(id PK,class_id,teacher_id,status); questions(classwork_id,id PK,questions) | Active owner/admin classwork reads; owner validated CRUD, counters server-only. Private questions have no client grants; owner/admin RPC only; students never receive keys. |
| classwork/{id}/comments | classwork_comments | id PK, classwork_id FK, author_id | Active owner/admin reads; owner creates/deletes, no updates. |
| studentAttempts | private.student_attempts | id PK, student_id FK, classwork_id, started_at | Default deny; attempt/grading RPC only. |
| submissions | submissions, private.submission_attempts | id PK, class_id FK, student_id FK, classwork_id, best_score; attempts(id PK) | Active owner/admin reads; scoped teacher grading and server submission only; private attempts default deny. |
| calendarEvents | calendar_events | id PK, teacher_id FK, class_id nullable, start_at | Active owner/admin reads; owner validated CRUD. |
| announcements; announcements/{id}/comments | announcements, announcement_comments | announcements(id PK,teacher_id,class_id,status,publish_at); comments(id PK,announcement_id FK) | Active owner/admin reads; owner validated post CRUD, counters server-only; comments insert/delete only. |
| activity; missingWork | class_activity, missing_work | activity(id PK,teacher_id,class_id,event_key UNIQUE); missing_work(student_id,classwork_id PK) | Active owner/admin reads; server writes. |
| attendance | attendance | (class_id,day) PK, teacher_id, marks | Active owner/admin reads; owner validated insert/update; no delete. |
| pointAwards; rewardRequests | point_awards, reward_requests | awards(id PK,class_id,student_id,points); requests(id PK,class_id,student_id,status) | Active owner/admin reads; owner creates/deletes immutable awards and decides pending requests through reward RPC; server creates requests. |
| conversations; conversations/{id}/messages | conversations, conversation_messages | conversations(id PK,teacher_id,class_id,student_id,unread); messages(id PK,conversation_id,author_id) | Active owner/admin reads; owner creates/updates allowed conversation fields, unread only decreases; immutable teacher messages; student messages server-only. |
| reminders | reminder_outbox | id PK, teacher_id FK, student_id FK, status | Active owner reads/queues own-student reminder; delivery updates server-only. |
| classRequests | class_requests | id PK, teacher_id FK, status, grade_level, section | Active owner/admin reads; approved teacher inserts pending only; admin decision RPC. |
| guardianReports; guardian contacts | guardian_reports; private.guardian_contacts | reports(student_id,period PK,teacher_id,preview); contacts(student_id PK,contact) | Active owner/admin reports read; server writes; private contacts accessed only through scoped RPC. |

| classes/{c}/questPlans/current | private.quest_plans | class_id PK/FK, revision, plan | RLS default deny, no client grants; scoped teacher edit RPC and sanitized student RPC only. |
 Guardian contacts are extracted from
roster fields, not a separate Firestore collection. The unknown-path catch-all maps
to default deny; the student section wildcard expands only to progress, activity,
lessonReads. All tables, including private tables, enable RLS. Owner means live
active teacher profile, matching app_metadata and class ownership. Admin requires
live active profile plus claim. Student checks include active class, teacher, roster
and current enrollment/device binding. Preserve rule field allowlists, immutable
ownership, bounds and server timestamps. S7 tightens direct admin roster writes into
server RPCs.

## Callable mapping

| Existing callable(s) | Target |
| --- | --- |
| createClass | create_class RPC |
| approveClassRequest, declineClassRequest | approve_class_request, decline_class_request RPCs |
| regenerateClassCode | regenerate_class_code RPC |
| createTeacherAccount, teacherPasswordLink | staff-admin Edge Function (Auth Admin API) |
| setTeacherStatus, setAdminRole | staff-admin Edge Function: live profile + Auth Admin operation, with recovery/reconciliation |
| signOutEverywhere | authenticated session-revocation Edge Function |
| provisionStudentAccount, issueStudentCode | provision_student, issue_student_code RPCs |
| updateStudentRoster, importClassRoster | update_student_roster, import_class_roster RPCs |
| joinStudent | join_student RPC |
| getStudentQuestTrack, getClassQuestPlan, publishClassQuestPlan | get_student_quest_track, get_class_quest_plan, publish_class_quest_plan RPCs + private catalog snapshots |
| studentAction | server progress engine + atomic action receipt/revision RPC; never client writes |
| beginLessonUpload, uploadLessonFile, publishLesson, getLessonFile | lesson-files Edge Function + private Storage |
| publishTextLesson, recordLessonRead | publish_text_lesson, record_lesson_read RPCs |
| teacherStudentOverview | teacher_student_overview RPC |
| syncTeacherLesson | authenticated lesson-sync Edge Function (teacher_bridge export) |
| getStudentClassroom, listStudentActivities | paginated classroom RPCs |
| beginStudentActivity, submitStudentActivity, reopenStudentAttempt | transactional attempt/grading RPCs; best-score retakes |
| setChapterGate | set_chapter_gate RPC |
| setGuardianContact, previewGuardianReports | scoped guardian RPCs |

## Trigger and schedule mapping

| Existing handler | Target |
| --- | --- |
| onSubmissionWritten | transactional submission effects; idempotent outbox for notices |
| onClassworkWritten | database trigger for counts/cleanup + lesson-sync outbox |
| onStudentWritten | roster trigger for student counts and activity |
| onAnnouncementCreated | announcement trigger + notification outbox |
| onConversationMessage | message trigger for preview/unread/notice |
| onRewardRequest | reward-request trigger + notification outbox |
| onAnnouncementComment, onClassworkComment | comment-count triggers + notification outbox |
| onClassReassigned | one atomic reassignment RPC; invalidates enrollments/codes |
| deliverReminder | DB outbox trigger + Edge consumer calling FCM HTTP v1; see push decision |
| nightlyRollup | idempotent pg_cron/Edge job, Manila dates, 21:00 Manila |
| publishScheduledClasswork | idempotent scheduled publication job, hourly |
| publishScheduledPosts | idempotent scheduled publication job, every five minutes |
| weeklyGuardianReports | idempotent weekly preview job, Friday 18:00 Manila; no email sent |

Source exports confirm **9 teacher-portal + 25 distinct edulearn callable exports, 10 Firestore
trigger handlers and 4 scheduled functions**, correcting the contract inventory.
The edulearn count of 26 counts two importClassRoster definitions as separate:
teacher_bridge.js supplies one through Object.assign, then index.js overrides it
with exports.importClassRoster. Both map to import_class_roster; only the final
export is deployed. There are 26 definitions but 25 distinct callable names.
The comment row represents two handlers; all ten are listed above.
The edulearn callable syncTeacherLesson is exported via Object.assign from
teacher_bridge.js. No function is intentionally dropped. Pure
rollup/progress math should be reused and tested rather than rewritten casually.

## Delivery gates

1. Schema, live role checks, class creation, hashed invitation provisioning and join;
   embedded Postgres RLS/transaction tests.
2. Hosted authentication and first-admin bootstrap through an authenticated operator;
   Supabase client adapters and the admin/teacher/student enrollment slice.
3. Progress, private catalogs, grading/retakes/reopening, lessons and all remaining
   portal repositories; migration tests for existing behavior.
4. Storage, Realtime, schedules, synthetic seeds, web/Android build and connected
   acceptance; update verification/CI/docs, then remove unused Firebase integration.

Gate 1 and part of gates 2/3 are implemented. The admin/student Supabase adapters
and web builds exist; teacher repositories and full acceptance remain incomplete.
See `supabase/README.md` for the current milestone and explicit feature limitations.

## Gate-1 review decisions and remaining acceptance evidence

Anonymous sign-ins are enabled in local config and in the supplied hosted project.
Supabase has no Firebase App Check equivalent. Use Turnstile CAPTCHA on anonymous
sign-ins (secret in hosted Auth settings/environment only), Auth per-IP throttling,
and the existing per-user/per-number RPC limits. Local SQL tests bypass Auth and
CAPTCHA; a hosted dev integration must prove anonymous sign-in, rejected missing/
invalid CAPTCHA and successful join. Never grant join_student to database anon:
an anonymous Auth session has database role authenticated.

Choose CLI + Docker for full local development once Docker is available; until then
embedded Postgres validates SQL, and the confirmed development-only hosted
project is the fallback for integration. Expose only public, never private.

Realtime publication follows existing snapshots in the repository: profiles,
staff_preferences, staff_notifications, school_settings, classes, roster,
enrollments, student_progress, lessons, chapter_gates, daily_performance,
monthly_stats, gradebook_settings, class_topics, reward_settings, classwork,
classwork_comments, submissions, calendar_events, announcements,
announcement_comments, class_activity, missing_work, attendance, point_awards,
reward_requests, conversations, conversation_messages, class_requests and
guardian_reports. Enable each only with the corresponding listener port and RLS
test; never publish private tables, answer keys, invite hashes or rate limits.

Official class codes keep candidateCodes() semantics: NFD accent removal,
uppercase letters only, CLASS fallback, at most five letters (first four when longer),
grade and first free A-Z suffix, e.g. RIZAL-4A. UNIQUE(class_code) and insert-on-
conflict retry serialize collisions without leaking a raw UUID to teachers. After
26 candidates, fail explicitly. Provisioning draws six unbiased 5-bit symbols from
extensions.gen_random_bytes(6); only code hashes and reservation hashes persist.

For B8 choose ON UPDATE CASCADE on enrollments(student_id,class_id), plus
mandatory deactivation in the reassignment transaction. The future roster-move RPC
locks roster/classes/enrollments, deactivates all affected enrollments, invalidates
invites, moves roster and related classwork/submissions/lesson references and
repoints enrollment class IDs atomically; progress stays keyed by stable roster ID.
Teacher reassignment of an unchanged class ID must also deactivate enrollments
and invalidate invites. No direct client reassignment write is granted. B8 remains
unimplemented; add reassignment.test.mjs when implementing it: enrolled-student
move has no FK failure, inactive old devices cannot read, progress survives,
related ownership moves, old teacher/codes fail, rollback leaves no partial move.
Cascade alone is not the authorization revocation mechanism.

When adding schedules, add a separate hourly pg_cron cleanup of private.rate_limits
where started_at is older than 24 hours (current windows are one minute). Never
remove current windows. Test boundary retention and repeated cleanup idempotency.
This is a new maintenance job, separate from the four migrated schedules.

### Storage mapping (six paths)

All buckets are private. Policies check live active teacher ownership and object
prefix, not merely a JWT claim. Validate size/type on creation and replacement;
use delete policies separately. Signed report sharing is short-lived and authorized.

| Firebase object path | Bucket / target prefix | Policy and limits |
| --- | --- | --- |
| lessons/{uid}/{file} | teacher-lessons / {uid}/{file} | Active owning teacher read/write; legacy general materials <25 MiB; PDF/TXT manuscripts use stricter <=10 MiB validation and approved MIME. |
| class-covers/{uid}/{file} | class-covers / {uid}/{file} | Active owning teacher read/write, image/*, <5 MiB (thus <=5 MB contract limit). |
| reports/{uid}/{file} | reports / {uid}/{file} | Active owning teacher read/write/list, <10 MiB, application/pdf, text/csv or text/calendar; scoped signed sharing. |
| stream/{uid}/{file} | stream / {uid}/{file} | Active owning teacher read/write, <25 MiB; preserve existing attachment types and validate file content, no cross-owner access. |
| profile-photos/{uid}/{file} | profile-photos / {uid}/{file} | Active owning teacher read/write, image/png or image/jpeg, <=2 MiB; validate decoded image. This client path is missing from legacy Storage allow rules; explicitly implement rather than preserve that omission. |
| classes/{classId}/lessons/{lessonId}/source | lesson-sources / {classId}/{lessonId}/source | No direct client read/write/list. Edge upload checks owning active teacher, exact lesson path, PDF/TXT MIME and bytes, nonempty <=10 MiB; server reads only after current enrollment plus published same-class lesson check (or active owning teacher). Return validated bytes, no reusable public URL. |

Storage tests must reject forged class/path, oversized uploads, MIME spoofing,
unpublished or foreign-class download, revoked device, and cross-teacher access.
Contract manuscript limits take precedence over the legacy 25 MiB generic bucket.

### Push decision

Retain Firebase Cloud Messaging only as the Android push transport; migrate Auth,
Firestore, Storage and Cloud Functions fully. deliverReminder becomes a transactional
reminder outbox plus Edge worker using FCM HTTP v1 and an environment-held Google
service credential. Store device registrations server-side, enrollment-bound and
revocable. Recheck teacher/student ownership before dispatch; preserve sent, failed,
rejected and no-device outcomes and remove invalid registration tokens. Use outbox
leases and retry keys; push transport can duplicate after an ambiguous failure, so
clients deduplicate by reminder ID. Test mocked FCM responses, no-device handling,
invalid-token removal, retry and revocation. No FCM credential enters Flutter or logs.
At final cleanup retain only firebase_core/firebase_messaging and minimum Android
FCM project registration needed for this transport; remove Firebase Auth/Firestore/
Storage/Functions dependencies, deployments, rules and emulator tooling after all
acceptance gates pass. Document this explicit Q3 exception in final app setup.

### Security evidence

The names below are planned automated Supabase tests unless identified as existing.
The current identity-enrollment.test.mjs uses real embedded PostgreSQL RLS/RPCs
with Auth stubs; it does not prove hosted Auth, Storage, Realtime or full acceptance.

| ID | Design satisfying requirement | Test proving it |
| --- | --- | --- |
| S1 | RLS on public/private tables, explicit grants, unknown resources denied. | Existing identity: every migration table enables RLS; extend catalog audit to every future table. |
| S2 | Live teacher approval and ownership in policies/RPCs, immutable owner fields. | Existing identity: only live approved admins create classes; teachers see only their classes; planned rls-parity cross-teacher write matrix. |
| S3 | Live active flag checked on each read/mutation, independent of JWT expiry. | Existing identity: live teacher disablement revokes teacher and student access without refreshing JWTs. |
| S4 | Admin app_metadata AND active admin profile/capability required. | Existing identity: only live approved admins create classes; planned admin-revocation tests every privileged endpoint with old JWT. |
| S5 | Keys in unexposed private table; teacher-only RPC, sanitized DTOs, no publication. | Planned answer-key-isolation: student direct/RPC/view/Realtime attempts and response traversal never reveal keys. |
| S6 | Current enrollment/device binding, own roster/progress, published same-class lessons only. | Existing identity join/recovery and expired/disabled tests; planned rls-parity lessons/classmate reads. |
| S7 | No direct client writes to identity/classes/roster/progress/codes; guarded server RPC only. | Existing identity join rejects profile/progress/enrollment updates; planned rls-parity all protected-table writes as each role. |
| S8 | Only active approved teacher inserts pending own request; admin decision RPC. | Planned class-requests rejects student, disabled teacher and forged owner/status. |
| S9 | Public client key only; secrets held outside repo/client builds; suppress secret logs. | Planned secret-scan gate: tracked files, web builds, APK and CI logs checked without printing matched secrets. |
| S10 | Six private bucket policies above; server-only manuscript access and byte validation. | Planned storage-isolation tests above, including enrollment revocation and size/type boundaries. |
| S11 | Definers use empty search_path, explicit grants and own role/active checks; no anon RPC grants. | Existing identity catalog/search_path/helper tests; planned all-RPC role/grant matrix and hostile search_path test. |
| S12 | Transaction-persisted failed-attempt counters by user/number plus provisioning/code limits. | Existing identity failed join throttles persist; planned rate-limit test each operation/window and parallel attempts. |

### Behaviour evidence

| ID | Design satisfying requirement | Test proving it |
| --- | --- | --- |
| B1 | Edge Auth administration plus live profiles/app_metadata, compensating cleanup and reconciliation on partial failure. | Planned admin-accounts: create/enable/disable/admin grant and fault injection across Auth/profile operations. |
| B2 | Admin-only class/decision RPCs; human-readable unique codes with conflict retry. | Existing identity admin-only classes and official codes tests; planned class-request approve/decline and concurrent code race. |
| B3 | School-wide unique number; six-character random code stored hashed; official roster name at join. | Existing identity provisioning enforces official numbers/hashes and join binds official identity. |
| B4 | Number-bound single-use invitation; same-device retry idempotent; recovery revokes old enrollment and preserves stable student ID/progress. | Existing identity join/recovery tests; planned hosted anonymous-auth-join integration. |
| B5 | Locked revision/action receipt transaction validates game actions, gates and rewards; hints capped at 3, 12-hour refill. | Planned game-actions port of backend/system-workflow/grade-quests fixtures, concurrent replay and clock boundary tests. |
| B6 | Private server grading; best score retained; scoped reopen; server due/time-limit enforcement. | Planned classroom-retakes port of retakes/classroom-overview, including concurrent submissions and exact deadline boundaries. |
| B7 | Validated private manuscripts, text RPC and idempotent lesson/classwork sync outbox. | Planned teacher-bridge parity and Storage integration: text/PDF publish/edit/archive and no duplicate sync. |
| B8 | Atomic cascade plus deactivation/repointing/invite invalidation; stable progress identity. | Planned reassignment.test.mjs scenarios specified above; add with B8 implementation. |
| B9 | Transactional effects and uniquely keyed notification/feed outbox preserve counters/missing work/chat/reward outcomes. | Planned trigger-parity compares legacy fixtures, repeated events, edits and deletes; mocked FCM worker tests. |
| B10 | Four migrated schedules use unique period/work keys, locks and idempotent upserts; guardian previews never send email. | Planned schedules-parity: Manila boundaries, duplicate runs, rollup fixtures, scheduled publication and no-email assertion; cleanup boundary tests. |
| B11 | RLS-scoped publication for existing listeners; apps reconcile events without refresh. | Planned Realtime cross-role integration plus connected admin/teacher/student dashboard and Android classroom check. |
| B12 | Session gate treats expired/revoked enrollment as join-required; translates auth errors into join UI. | Planned Flutter session-gate tests and physical Android F1/F2 expiry/recovery check; no raw error/connectivity fallback. |

### Order and risks

Implement in order: schema -> auth/roles -> RLS + tests -> server functions -> each
app (admin, teacher, student) -> synthetic seeds -> docs/CI and final acceptance.
Do not confuse the gate-1 SQL test result with a migration acceptance result.
Version all schema changes; reset from empty and port seeds without importing live
synthetic Firestore data. Keep reviewable commits on supabase-migration only.

Known risks: Docker absent; production project remains separate; Auth profile/metadata
operations span services and need compensation; CAPTCHA requires client work;
Realtime authorization/revocation needs integration tests; grading and game replay
must preserve legacy semantics; B8 cascades require explicit revocation and rollback
tests; signed URLs and MIME spoofing require Storage validation; FCM is external
and cannot provide exactly-once delivery; Manila schedule boundaries must survive
UTC deployment. Hosted development deployments do not establish complete app cutover or acceptance.

Current validation: **16 local backend tests** pass, including server-engine parity,
request decisions, roster transfers, progress revisions, replay and live revocation.
The catalog assertion checks RLS on every migration table. The hosted synthetic
workflow passed actual anonymous Auth, class creation, enrollment, Grade 6 loading,
server action/replay, denied forged writes, outsider isolation and teacher
disablement. Probe accounts/data were removed afterwards. Admin and student web
builds compiled; 10 admin and 61 student Flutter regression tests plus 5 new
client-key/model tests passed. These are not full acceptance: teacher repositories,
staff management, classroom parity, Storage, Realtime, schedules, first real admin
login, Android acceptance and hosting cutover remain outstanding. CAPTCHA is not
configured in the hosted project yet.
