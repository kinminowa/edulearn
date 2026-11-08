# EduLearn system diagrams — index and verification notes

Diagrams of the EduLearn classroom pilot as built. They were drawn from the repository at commit **f4171aa** (7 Nov 2026). That commit only adds the audit report on top of the live build 30 (2d604fd), so the application code is the same as production.

- **Source of truth:** application code and Supabase migrations. Nothing is taken from plans or marketing text.
- **Planned items:** dashed and labelled "(planned)".
- **Excluded data:** no credentials, signing keys, real student details or private test codes appear anywhere.
- **Source changes:** none. HEAD stayed at f4171aa from start to finish; the only new files are the untracked `docs/diagrams/`.

## Files

| File | Pages | What it shows |
|---|---|---|
| `01-conceptual-framework.drawio` | 1 | Input → Process → Output view of the implemented system. Outputs are things the software produces; no learning outcomes are claimed. |
| `02-software-architecture.drawio` | 1 | Three tiers: static delivery (Firebase Hosting, GitHub Releases), clients (student Android app, teacher and admin web portals) and the Supabase backend. Legacy Firebase code is shown as not deployed. |
| `03-dfd-context.drawio` | 1 | Context DFD: one process (0) with four external entities. |
| `04-dfd-level-0.drawio` | 1 | Level 0: processes 1.0–6.0 and data stores D1–D11. |
| `05-dfd-level-1.drawio` | 6 | Level 1: one page for each of processes 1.0–6.0. |
| `06-dfd-level-2.drawio` | 4 | Level 2 for 1.2 (student enrollment), 1.4 (staff password reset), 4.2 (game action) and 5.3 (activity submission). |
| `07-system-flowchart.drawio` | 4 | Overall swimlane flowchart, then student, teacher and admin flowcharts. |
| `08-use-case.drawio` | 4 | Overall use-case diagram, then student, teacher and admin use-case diagrams. |
| `EduLearn-System-Diagrams.pdf` | 23 | Cover and contents page plus all 22 diagram pages. Each page title and subtitle gives a short explanation. |
| `png/` | 22 | One PNG per page at 2× scale (about 3200 × 2360 px). |
| `svg/` | 22 | One SVG per page. Colours are fixed to the light theme so the diagrams stay readable in dark-mode viewers. |
| `src/` | — | Generator and export scripts (see "Rebuilding"). |

PNG and SVG names follow `<file>--<page>`, for example `05-dfd-level-1--dfd_l1_4.png`.

## Notation

- **DFDs** use Gane & Sarson notation.
  - Shapes: external entities are square boxes, processes are rounded boxes with the ID in a header, and data stores are open-ended boxes with a D-number.
  - Every arrow is a named data flow.
  - A double-headed arrow is a read flow and a write flow between the same process and store, merged to cut clutter. Its label lists each flow with ▸ or ◂ for direction.
  - An entity or store marked `*` is drawn more than once on the same page to avoid crossing lines.
  - On Level 2 pages, dashed grey processes are sibling Level 1 processes, shown only for context.
- **Numbering:** `0` = context, `1.0`–`6.0` = Level 0, `x.y` = Level 1 (children of x.0), `x.y.z` = Level 2 (children of x.y).
- **Balancing:**
  - Each child diagram has exactly the parent's external flows and store flows, after composite flows are split (see the data dictionary).
  - `src/build_diagrams.py` checks context ↔ L0 ↔ L1 ↔ L2 balance on every build and refuses to write the files if any level is unbalanced.
- **Flowcharts** use standard symbols:
  - terminator for start and end;
  - rounded rectangle for a process step;
  - diamond for a decision;
  - parallelogram for user input;
  - cylinder for Supabase data or a function;
  - dashed grey for planned items.
- **Use cases** use UML notation.
  - «include» means the base use case always performs the included one. The arrow points from base to included.
  - «extend» means the extension is optional. The arrow points from the extension to the base.
  - They are used only where the code shows that relationship:
    - Play level «include» Read clues and Answer discovery.
    - Use a hint «extend» Answer discovery.
    - Review submissions «include» Return grade & feedback.
    - Reopen attempt «extend» Review.
    - Assign to selected students «extend» Create quiz.
    - Create teacher account «include» Get password setup link.
    - Regenerate class code «extend» Create / edit / archive class.
    - Import from CSV «extend» Add student.
    - Reset forgotten password «extend» Sign in.
- **Colours:**
  - blue = student;
  - green = teacher;
  - orange = administrator;
  - purple = shared Supabase services;
  - yellow = DFD processes;
  - grey = external or hosting;
  - dashed grey = planned or not deployed.

## Data stores (logical store → physical tables)

| Store | Name | Supabase objects |
|---|---|---|
| D1 | Accounts & Profiles | `auth.users`, `public.profiles` |
| D2 | Classes & Class Requests | `public.classes`, `public.class_requests`, `public.chapter_gates` |
| D3 | Roster & Enrollments | `public.roster`, `public.enrollments`, `private.student_invites` |
| D4 | Lessons & Announcements | `public.lessons`, `public.lesson_reads`, `public.announcements`, Storage bucket `lesson-sources` |
| D5 | Classwork & Answer Keys | `public.classwork`, `private.classwork_questions` |
| D6 | Submissions & Attempts | `public.submissions`, `private.student_attempts`, `private.submission_attempts` |
| D7 | Game Progress | `public.student_progress`, `private.action_receipts`, `private.quest_catalogs`, `private.quest_archives` |
| D8 | Attendance & Reminders | `public.attendance`, `public.reminders` |
| D9 | Classroom Events | `public.classroom_events` (payload-free change notices) |
| D10 | School Settings | `public.school_settings` |
| D11 | Rate-limit Counters | `private.rate_limits` |

## Processes

| Level 0 | Level 1 | Level 2 |
|---|---|---|
| 1.0 Authenticate & Enroll | 1.1 Register device account · 1.2 Enroll student with join code · 1.3 Sign in staff & check role · 1.4 Reset staff password | 1.2.1 Check rate limit · 1.2.2 Verify join code & student number · 1.2.3 Bind account to roster · 1.2.4 Consume invite & confirm; 1.4.1 Accept reset request · 1.4.2 Email reset link · 1.4.3 Verify link & set new password |
| 2.0 Administer School Records | 2.1 Manage classes & class codes · 2.2 Decide class requests · 2.3 Maintain student roster & join codes · 2.4 Manage teacher accounts · 2.5 Maintain school settings | — |
| 3.0 Publish Classroom Content | 3.1 Publish text lesson · 3.2 Upload & store lesson file · 3.3 Post announcement · 3.4 Deliver lessons & record reads | — |
| 4.0 Run Gameplay & Track Progress | 4.1 Load quest track · 4.2 Process game action · 4.3 Report progress to teacher | 4.2.1 Validate request & identity · 4.2.2 Load game context · 4.2.3 Check replay & chapter gate · 4.2.4 Apply rules in game engine · 4.2.5 Commit state & receipt |
| 5.0 Deliver & Grade Activities | 5.1 Author & assign classwork · 5.2 Start activity attempt · 5.3 Submit & score activity · 5.4 Review, grade & reopen | 5.3.1 Check attempt window · 5.3.2 Score against private key · 5.3.3 Store submission & release rules |
| 6.0 Track Attendance, Reminders & Change Notices | 6.1 Record attendance · 6.2 Send class reminders · 6.3 Notify classroom changes | — |

Level 2 is drawn only for the four processes with real internal branching. The others are single RPC calls whose steps are not worth a further page.

## Data dictionary (composite flows)

| Composite flow (context / Level 0) | Split at Level 1 into |
|---|---|
| school administration requests | class & roster updates · teacher account actions · class request decisions · school settings |
| school records & codes | school records · student join codes · teacher password setup link |
| class & code requests | class requests · replacement code request |
| classwork & grading input | classwork & answer keys · grades, feedback & reopen requests |
| attendance sheet & change notices | attendance sheet · classroom change notices |
| reminders & change notices | class reminders · classroom change notices |

## Source evidence

Paths are relative to the repository root.

| Claim in the diagrams | Evidence |
|---|---|
| Production backend is Supabase; Firebase backend code is legacy | `packages/edulearn_backend/lib/edulearn_backend.dart` (`BACKEND == 'supabase'`); `apps/teacher_web/lib/main.dart` (Supabase mode runs `ConnectedTeacherPortal` and returns before Firebase starts); `apps/student_app/lib/core/firebase_backend.dart` |
| Firebase Hosting serves static files; APK downloads redirect to GitHub Releases | `firebase.json` (hosting sites); `tools/stage-connected-release.mjs` (writes the `/downloads/*` → GitHub Releases 302 redirects at release time) |
| Student join: rate limit → verify roster, class and invite → bind → consume invite | `supabase/migrations/20261023000100_identity_enrollment.sql` (`join_student`, `take_rate_limit`, `provision_student`, `issue_student_code`) |
| Classes, class requests, class codes, roster updates | `supabase/migrations/20261023000200_school_management.sql`, `20261023000300_class_code_parity.sql` (`create_class`, `update_class` deactivates enrollments only when teacher or grade changes, `approve_class_request`, `regenerate_class_code`) |
| Server-validated gameplay, receipts, chapter gates | `supabase/functions/student-api/index.ts`; `supabase/functions/_shared/engine.mjs`; `supabase/migrations/20261023000400_server_progress.sql`, `20261023000500_action_context_lookup.sql` |
| Lessons, files, classwork, private answer keys, server scoring | `supabase/migrations/20261023000600_connected_classroom.sql` (`teacher_workspace`, `begin_student_activity`, `submit_student_activity`, `get_lesson_for_read`); `20261023000700_teacher_file_lessons.sql`; `20261024001000_file_lesson_parameter.sql`; `supabase/functions/lesson-api/index.ts` |
| Selected-student classwork and reopening attempts | `supabase/migrations/20261028000300_selected_student_classwork.sql` |
| Teacher accounts, admin role, teacher status, password setup link | `supabase/functions/staff-admin/index.ts`; `supabase/migrations/20261023000800_live_progress_and_staff.sql` (`server_create_teacher_profile`, `server_set_teacher_status`, `server_set_admin_role`, `server_commit_game`) |
| Change events: which tables fire them | `supabase/migrations/20261023000900_classroom_live_events.sql` (triggers on lessons, classwork, submissions, roster, student_progress, lesson_reads, announcements, profiles on update) and `20261028000100_attendance_reminders.sql` (reminders). `classes` and `attendance` have no event trigger. |
| Revoked sessions are blocked | `supabase/migrations/20261025000100_revoked_sessions.sql`, `20261025000200_session_hook_schema_access.sql` |
| Attendance and reminders | `supabase/migrations/20261028000100_attendance_reminders.sql`, `20261028000200_attendance_reminders_hardening.sql` |
| Teacher portal calls (production) | `apps/teacher_web/lib/features/connected/*.dart`: 13 RPCs (`attendance_sheet`, `get_classwork_questions`, `issue_student_code`, `publish_announcement`, `publish_text_lesson`, `reopen_student_attempt`, `request_class`, `return_submission`, `save_attendance`, `save_classwork`, `send_reminder`, `set_lesson_status`, `teacher_workspace`) plus lesson-api upload |
| Admin portal; school reports are a placeholder | `apps/admin_web/lib/`; `apps/admin_web/lib/features/reports/school_reports_page.dart` ("coming in a later release") |
| Gabay help is local (Filipino words with Chinese and English support, bundled audio) | `apps/student_app/lib/features/gabay/gabay_content.dart`, `gabay_audio.dart` |
| Staff password reset email goes through custom SMTP (Gmail, port 587) | Supabase Auth settings checked during the build 25–29 release work. The SMTP password is not stored in the repository. |

### Corrections made while checking the diagrams against the code

These were fixed in the diagrams before export:

- Removed a "change event" flow from 2.1 (classes has no event trigger).
- Added 2.1 → D3 "enrollment status" (`update_class` deactivates enrollments on teacher or grade changes; section and subject edits preserve them).
- Added 2.4 → D9 "change event" (teacher profile updates notify that teacher's classes).
- Added 1.2.4 → D3 "invite used".
- Added rate-limit counters (D11) for every process that calls `take_rate_limit`.
- Added the student profile write to D1 and the change events from 1.0 and 4.0.

## Planned or unused items (marked, not shown as working)

- **Admin school-wide reports:** a placeholder page. Shown dashed as "(planned)" in the architecture, flowchart and use-case diagrams.
- **`set_chapter_gate`:** this RPC exists in `20261023000400_server_progress.sql`, but no production client calls it. Chapter gates are read during gameplay (4.2.3), but nothing in the production portals sets them.
- **Legacy Firebase screens:** the teacher web app still contains Firebase-era screens: Messages, chapter-gate toggles and guardian reports under `apps/teacher_web/lib/features/`. Production builds run the separate connected portal instead, so these screens are not reachable and are not drawn.

## Open questions

1. **Student-app Realtime scope.** The connected classroom subscribes to `classes`, `classroom_events` and `enrollments`, re-reads the authorized classroom DTO on reconnect/resume, and keeps a 30-second visible-route fallback. The session gate separately polls class access. The diagrams show "classroom change notices" in general terms.
2. **Teacher Analytics, Calendar, Rewards and Reports pages.** They make no write calls. They are treated as read-only views of `teacher_workspace` data, inside "View student progress & gradebook". Whether Rewards should become its own use case is a product decision.
3. **Teacher portal Settings page.** It makes no backend writes in the connected portal, so it is not modelled. If it should store preferences on the server, that would be new behaviour.
4. **Live build vs inspected commit.** Production is build 30 (2d604fd). The inspected commit f4171aa adds only `docs/audit-2026-11-07.md`, so there is no code difference. Confirm this before citing the diagrams for a later build.
5. **Hosted configuration not in the repository.** SMTP and Auth settings (for example the Gmail sender and port 587) were checked in the Supabase dashboard during the release work and are not in source control. They could change without a commit.

## Rebuilding

```powershell
python docs/diagrams/src/build_diagrams.py               # writes the .drawio files; fails if any DFD level is unbalanced
powershell -File docs/diagrams/src/export.ps1 -Formats png,svg -Scale 2   # needs draw.io Desktop
python docs/diagrams/src/make_pdf.py                      # cover page + all pages -> EduLearn-System-Diagrams.pdf (needs pypdf)
```

The `.drawio` files open and edit in draw.io Desktop or diagrams.net. If you edit a file by hand, regenerating overwrites the edit, so either edit `build_diagrams.py` instead or stop regenerating that file.
