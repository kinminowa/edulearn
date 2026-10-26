# Grade 4–5 expansion verification — 26 October 2026

## Scope

Grades 4, 5 and 6 share one Android app, all 18 characters, controls, game actions and four quarter worlds. Each grade contains 120 learning days. Grades 4 and 5 add 100 original days each to their 20 retained starter lessons; Grade 6 content is unchanged. The [content report](../quarter-worlds/07-grade4-5-expansion.md) records institutional sources, course organization and teacher-review-pending status.

## Automated and hosted checks

- [GitHub run 40293005979](https://github.com/kinminowa/edulearn/actions/runs/40293005979), code commit `fadaf68`: both `checks` and `integration` passed on Node 22 and Flutter 3.41.6. This includes all app/portal Flutter suites, world logic, 58 Supabase tests, 37 student-function tests, teacher-function tests, JavaScript type checking, Firestore rules, release validation and all 12 Firebase integration scenarios.
- Local engine tests validate all 120 days per grade, source references, translation/source matching, distinct readings/questions, reward integrity, all former starter progress positions, complete expanded journeys and teacher-edit retention. They reject unearned future credit and cross-grade actions.
- Flutter tests cover all 18 character IDs saving/restoring in both grade catalogs, 120-level map pagination, retained progress and the same `ChapterPreviewMap` component used by Grade 6.
- Real hosted staging tests for both grades passed enrollment-derived grade routing, 120-day catalogs, Andres selection, wrong-answer reward rejection, correct answers, completion/resume, cross-grade action denial and cross-class lesson denial. Hosted upgrade tests preserved all 20 former completions, 400 earned XP and character selection without granting added lessons.
- Fresh dependency audits: zero known vulnerabilities in Supabase and both Firebase function trees. No dependency upgrades or forced audit fixes were required for this change.

## Android evidence

Device: TECNO KL5, Android 14/API 34, ARM64. The initial acceptance used separate QA package `ph.edulearn.edulearn.qa` and synthetic staging classes. The production follow-up uses the normal package and separate temporary production classes. Real classroom records were not used as test fixtures.

Both grades passed normal native enrollment, initial Andres selection, the correct grade-specific first lesson, a teacher-published classroom lesson, correct-answer feedback/reward, Day 1 completion and Level 2. A cold restart preserved the complete game-state hash exactly:

| Grade | Current lesson after restart | Completed/claimed | XP | Teacher lesson read | State SHA-256 |
|---|---|---|---|---|---|
| 4 | `g4.q1.a.d2` | Day 1 / its mission | 20 | Yes | `e88d61f6db33cddc2e1aedc1edd8e926a2103a72dc79726f3dd33fa0b7d043ff` |
| 5 | `g5.q1.a.d2` | Day 1 / its mission | 20 | Yes | `bd68f224e1fc5dec1d5ab5a5c928b2863d9ed8ec045e509ac73aef25f9090ef3` |

Later-quarter acceptance seeds synthetic prerequisites at levels 6, 31, 56 and 91, then exercises the normal phone UI for world rendering, Andres carry-over, walking, grade-specific reading/question and correct feedback. This is representative native coverage, not a manual playthrough of all 240 Grade 4–5 days. Full-course progression is covered by automated tests.

All eight later-quarter phone cases passed (four per grade). QA build 20 also passed the shared interactive map checks for both grades: correct grade-specific titles, 120 available course levels, Day 1 complete, Day 2 unlocked, later levels locked, and the saved Andres selection. Updating QA19 to QA20 preserved progress. Returning-student enrollment into Grade 4 preserved the exact original Day 2 state hash. Scoped staging cleanup confirmed zero remaining temporary classes, learners or actors.

## Build and rollout boundary

QA build 20 is version `0.1.0`, ARM64 version code `2020`. Its APK SHA-256 is `c8e6e9969a66a3342c21b1b5dedf2534f9ab10475e380e959db31318845eb6cd`. Signature verification passed with release certificate SHA-256 `4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8`.

Private screenshots, exact state comparisons, logs and APKs are retained under ignored `work/grades-2026-10-26`. This directory includes credentials and synthetic enrollment codes and must not be published.

## Production follow-up

The previous production student API source was backed up before deployment. Production `student-api` version 8 is active; `lesson-api` and `staff-admin` remain version 3. No database migrations were required. Live production tests passed both grades' enrollment-derived 120-day routing, character selection, wrong/correct answers, completion/resume, cross-grade action denial and cross-class lesson denial. Separate owned-fixture upgrades retained all 20 starter completions and 400 XP, selected the earliest added prerequisite, rejected unearned future access and were idempotent.

Production ARM64 build 21 (package `ph.edulearn.edulearn`, version code `2021`, version `0.1.0`) installed successfully as an upgrade using the same release certificate. APK SHA-256: `e8c3ea56ba3d73e7dcfefe6f0c1838fdd9d497b953d41591835dc68c78517a08`. Public APK download links are not automatically updated by this operation. The software checks do not constitute school approval of the newly authored curriculum or translations.

Both grades passed production enrollment, Andres selection, teacher-lesson reading, the correct grade-specific first game question/reward, Day 1 completion, Level 2, cold restart with exactly the state hashes in the table above, and the interactive 120-level shared map. A USB authorization interruption during Grade 4 feedback verification was recovered from the server-saved correct-answer claim; no progress reset or repeated reward was required. The native Grade 4 completion/restart/map checks then passed, followed by the complete Grade 5 journey.

The app was returned to sign-in. Scoped production cleanup confirmed zero remaining temporary classes, learners or actors. The phone's original USB stay-awake setting (`0`) was restored. Production build 21 remains installed. The legacy teacher-page stage formatter was also updated to recognize expanded Grade 4–5 chapter IDs; its focused regression suite passed. The connected production teacher portal already displays the server-provided completed/total-day summary.
