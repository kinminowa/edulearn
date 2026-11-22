# AI automation acceptance continuation — 2026-11-21

Source: `54b177d` on `feature/ai-automation` (Phases 1–4). This run continued
the remaining acceptance work from the terminal handoff. All live checks used
the disposable QA project, synthetic accounts, and the mock AI provider.

## Browser results

- Teacher release web build: passed with an absolute output path.
- Class insights: displayed the seeded weak topics (Anyong Lupa and Anyong
  Tubig, 33% correct) and missed questions (67% missed).
- Remedial quiz: opened the generator with insight-derived content, generated
  an editable draft, and published it to the synthetic class.
- Weekly summary: generated a reviewable draft and changed to approved after
  the teacher clicked Approve. All seven teacher-script assertions passed.
- Admin release web build: passed with an absolute output path.
- CSV import: preview showed two valid rows and one invalid email; both valid
  synthetic teachers were created. The UI reported that password emails were
  not sent to the `.test` addresses. Email delivery is not validated by this run.
- Reports: displayed the week 2026-11-15 through 2026-11-21 and all three report
  sections. Excel downloaded with HTTP 200, 4,270 bytes and a ZIP signature;
  PDF downloaded with HTTP 200, 8,459 bytes and a PDF signature.

## Issues encountered during acceptance

- Relative Flutter web output paths produced incomplete assets or shader output
  errors on this Windows installation. Fresh absolute output paths produced
  complete working bundles. Updated `docs/ai-automation.md` accordingly.
- The existing QA teacher had exhausted its ten daily generations. The limit
  message appeared correctly. Reset only this synthetic account's current-day
  usage counters in QA to finish acceptance; no quota settings were changed.
- One later AI request returned the generic service-failure message. A subsequent
  full teacher run passed. The intermittent backend failure remains undiagnosed.
- Fixed the local browser scripts' overly strict text matchers and download
  capture. Downloads are checked using the browser's actual signed storage GET,
  since a download popup may have an empty URL.

## Evidence and scope

Screenshots and the corrected local browser scripts are retained in ignored
`work/ai-automation-acceptance/`. The original terminal test-gate log was inspected:
668 tests passed (Supabase 151, backend 19, core 38, UI 8, admin 110, teacher 162,
student Flutter 130, student Node 50), and workspace analysis exited successfully.
Those suites were not rerun because application source was unchanged in this
continuation.

Dashboard servers were stopped after their checks. QA fixtures were retained for
further review. No production deployment, GitHub push, or phone installation was
performed. Existing diagram and survey changes were left untouched.

## Follow-up: intermittent student-api 503

- Symptom: occasional `{"error":"unavailable"}` (HTTP 503) from student-api, seen on QA when a
  learner finished a day and once on a quest-track read.
- Evidence (QA `pg_stat_statements`): `server_game_context` mean 230 ms, max 7.2 s;
  `server_commit_game` mean 296 ms, max 7.7 s. PostgREST runs with `statement_timeout=8s`
  (authenticator role), and both calls move the ~205 kB (compressed) quest catalog. Calls that
  exceed 8 s are cancelled (and not recorded), and student-api reported them as 503.
- Fix (student-api): one retry for transient database errors only (statement/lock timeout,
  serialization, deadlock, dropped connection), after 400 ms. Safe because a cancelled statement
  is rolled back, the context read is read-only, and commits are guarded by the revision check
  and action receipt. Permission/validation errors are never retried. The final catch-all now logs
  the error type so any remaining 503 is diagnosable from the function logs.
- Verified: unit test (timeout retried once, second failure still 503, 42501 not retried); full
  Supabase suite 152/152; deployed to QA; learner day completions ran without 503.
- Not changed: the underlying cost of sending the full catalog on every request. If 503s persist on
  a larger class, the next step is to stop returning the catalog from `server_game_context` when
  the client already has it.

## Student release build

`flutter build apk --release` (QA flavor) succeeded after the Phase 4 commit:
`app-release.apk`, package `ph.edulearn.edulearn.qa`, label "EduLearn QA", version 0.1.0+34.
Not installed on a phone.
