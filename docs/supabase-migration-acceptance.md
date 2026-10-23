# Supabase migration — acceptance contract

**Purpose:** the definition of "the Supabase integration is successful". Codex implements the migration; the work is accepted only when every **must** item below passes and is checked off with evidence (a test name, command output or screenshot). Give this file to Codex as its brief.

- **Baseline:** commit `a1e6659` on `main` (Firebase). Every behaviour listed here works and is tested on that commit.
- **Work on a branch:** `supabase-migration`. `main` stays on Firebase until this contract passes, so it's always possible to go back.
- **Synthetic data only.** No real student names until the school's data-consent decision (go-live runbook A7).

## 0. Decisions to record first (ADR 002)

Codex writes `docs/adr/002-supabase.md` before coding. It answers:

| Decision | Options | Recommendation |
|---|---|---|
| Scope | (a) Full move: Supabase Auth, Postgres, Storage, Edge Functions. (b) Postgres only, keeping Firebase Auth/Functions | **(a)**. Firebase Cloud Functions need the Blaze plan, which is the current blocker |
| Server logic | Edge Functions (TypeScript/Deno) vs Postgres functions (`security definer` RPC) | Postgres functions for transactional rules (enrollment, grading, rewards, codes); Edge Functions only where Node/HTTP is needed (file upload validation, scheduled jobs) |
| Roles | Where `admin` / `teacher` / `student` live | `profiles` table (role, active) **plus** `auth.users.raw_app_meta_data.role`. **Never `user_metadata`**: users can edit it themselves |
| Student sign-in | Supabase anonymous sign-ins + passcode join | Same model as today: an anonymous user, then `join_student(number, code)` binds the enrollment |
| Realtime | Which tables publish changes | Only those the teacher dashboards and student app listen to today (`snapshots()` call sites) |
| Local development | Supabase CLI + Docker, or a hosted dev project | CLI + Docker if possible (Docker isn't installed on the dev laptop yet). Otherwise a separate free **dev** project, never the production one |

## 1. Scope inventory (from `a1e6659`)

| Area | Count | Where |
|---|---|---|
| Dart files using Firestore / Auth / Functions / Storage | ≈45 (teacher_web 18, core 6, admin 3, student 3, …) | `apps/*/lib`, `packages/edulearn_core/lib` |
| Firestore read/listen/write call sites | 162 | same |
| Callables (teacher-portal) | 9 | `firebase/functions/src/admin/callables.ts`, `account.ts` |
| Callables (edulearn) | 26 | `apps/student_app/firebase/functions/src/*.js` |
| Firestore triggers | 17 | `firebase/functions/src/{triggers,stream,messages,rewards,admin/propagate}.ts` |
| Scheduled jobs | 7 | `nightlyRollup`, `publishScheduledClasswork`, `publishScheduledPosts`, `weeklyGuardianReports`, … |
| Security rules | 494 lines Firestore + 36 Storage | `firebase/firestore.rules` (generated), `firebase/storage.rules` |
| Behaviour tests | 9 rules tests, 10 integration tests, 61 student / 29 teacher / 10 admin Flutter tests | see §6 |

Codex adds a **mapping table** to ADR 002 listing every collection → table, callable → RPC/Edge Function, trigger → DB trigger/job, schedule → `pg_cron`/scheduled function. **Nothing on the list may be silently dropped.** Anything removed on purpose is stated with a reason.

## 2. Security — must (blocking)

Each item needs an **automated test** against Supabase (pgTAP, or supabase-js tests run as each role), replacing `rules/firestore-rules.test.js`.

| # | Requirement | Today's test |
|---|---|---|
| S1 | **RLS enabled on every table**; no table readable or writable without a policy (default deny) | "unknown collections are closed" |
| S2 | A teacher reads and writes only their own classes and class data | "approved teacher reads only their own classes" |
| S3 | A **disabled** teacher (`active = false`) loses access immediately, even with an unexpired JWT | "disabled teacher loses access" |
| S4 | Admin access needs an **active admin profile row**, not only a JWT claim; a revoked admin's old token gets nothing | "admin access needs the token claim and an active users record", `admin-revocation.test.js` |
| S5 | **Answer keys** (`classwork` private questions) are never readable by students, directly or through any RPC/view/Realtime channel | "answer keys are readable by the owning teacher only" |
| S6 | Students read only their own enrollment, their own progress and **published** lessons of their own class; never classmates or other classes | two student tests |
| S7 | Clients **cannot write** roles, profiles, enrollments, classes, class codes, the roster or progress directly; only server functions can | "roles, enrollments, classes … cannot be written directly" |
| S8 | Class requests only from approved teachers | "only approved teachers can file class requests" |
| S9 | The **`service_role` key never appears** in any Flutter app, web build, repo file or CI log. Clients use only the anon key. Check with `git grep` and by searching `build/web` | new |
| S10 | Storage: private manuscript files are readable only through the server after an enrollment check; teacher uploads only under their own path; size and type limits kept (PDF/TXT ≤ 10 MB, covers ≤ 5 MB, photos ≤ 2 MB) | `backend.test.js` (forged upload rejected) |
| S11 | `security definer` functions set `search_path`, check the caller's role and active flag themselves, and are **not** granted to `anon` unless intended (only `join_student` after an anonymous sign-in) | new |
| S12 | Rate limits kept for join, provisioning and code attempts | `limit()` in `index.js` |

## 3. Behaviour parity — must

| # | Requirement | Today's evidence |
|---|---|---|
| B1 | Admin: create teacher (account + role + profile together), disable/enable, set admin role | `admin-accounts.test.mjs` |
| B2 | **Only admins create classes**; each gets a unique official class code (DB unique constraint); approve/decline class requests | ADR 001, `system-workflow.test.js` |
| B3 | Provisioning: unique school-wide student numbers, six-character passcodes stored **hashed**, official roster name used at join | `admin-student-workflow.test.js` |
| B4 | Join and recovery: passcode bound to number, single use; a replacement code moves the same progress and revokes the old device | `backend.test.js` |
| B5 | Game actions: server-validated, **idempotent by action id**, no double rewards; chapter gates; hints (3, 12-hour refill) | `backend.test.js`, `system-workflow.test.js`, `grade-quests.test.js` |
| B6 | Classroom: server grading without exposing keys; **retakes keep the best score**; teacher **Reopen attempt**; due date and time limit checked on the server | `retakes.test.js`, `classroom-overview.test.js` |
| B7 | Teacher manuscripts (text, PDF upload) and Classwork sync | `teacher-bridge.test.js` |
| B8 | Class reassignment moves students, classwork, submissions etc. and invalidates old enrollments | `admin-accounts.test.mjs` |
| B9 | Counters, activity feed, missing work, notifications (today's triggers) produce the same results | teacher Flutter tests + manual |
| B10 | Scheduled jobs exist and are idempotent: nightly rollup, scheduled posts/classwork, weekly guardian previews (no email sent) | unit tests of rollup math |
| B11 | Live updates: teacher dashboard and Student App page update without refresh when a student acts | `classroom-overview.test.js`, manual |
| B12 | Stale or expired session on the phone shows the join screen, never "Connect to the internet" or raw errors | acceptance F1/F2 |

## 4. Data and environments — must

- D1 Schema as **versioned migrations** in `supabase/migrations/`, applied from empty by `supabase db reset` with no manual SQL.
- D2 Seed scripts ported (`tools/seed-demo`, the classroom preview, `tools/seed/seed.mjs` demo school) and producing the same demo logins as START_HERE.
- D3 Local start/stop documented in START_HERE (replacing the Firebase emulator instructions). The three apps run against it, and the phone build reaches it over USB/Wi-Fi.
- D4 Production project keys kept outside the repo: `--dart-define` / env files in `.gitignore`. A dev project is separate from production.
- D5 The live Firestore data is synthetic, so no migration is required. Say so explicitly in ADR 002 rather than writing an importer.

## 5. Quality gates — must

- Q1 `./tools/verify.ps1 -Integration` updated for Supabase and **green**: analyze (no errors), all Flutter tests, backend tests, the RLS test suite and the integration suite.
- Q2 CI (`.github/workflows/ci.yml`) updated and green on GitHub.
- Q3 Firebase code and config are **removed** at the end (`firebase.json`, functions, rules tooling, Firebase packages in the pubspecs), not left half-used. Or ADR 002 states exactly what stays and why.
- Q4 Docs updated: README, START_HERE, `docs/architecture.md`, go-live runbook, COMPLETION-REPORT.
- Q5 Small, reviewable commits on `supabase-migration` (schema, auth, each app, functions, tests, docs). No single "migrate everything" commit.

## 6. How the work is accepted

When Codex says it's done, Claude runs this on the `supabase-migration` branch and reports pass/fail for every ID:

1. **Review the diff** (code review, focused on S1–S12 and any key leaks).
2. `git grep -nE "service_role|SUPABASE_SERVICE" -- . ':!docs'`, plus a search of `apps/*/build/web` and the APK for the service key (S9).
3. `supabase db reset`, then run the RLS suite (S1–S8, S11) and the integration suite (B1–B10).
4. `./tools/verify.ps1 -Integration` (Q1) and the CI result (Q2).
5. Seed demo data (D2). Run the three-way connected-data check (admin → teacher → student) and **the phone**: join, Classroom, a quiz with retake, the teacher and admin views (B11, B12).
6. `docs/acceptance-checklist.md` sections 1–4 on the migrated system.

**Merge to `main` only when every must item passes.** Anything that fails goes back to Codex with the test output.
