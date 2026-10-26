# EduLearn system audit - 25 October 2026

## 1. Executive summary

**Recommendation: NOT READY for release acceptance.** Local fixes and automated regression work are complete for the defects listed as fixed below. Full-system acceptance remains incomplete.

The audited directory is `C:/Users/Quinjoa/Documents/Codex/2026-10-21/google-drive-plugin-google-drive-openai-2/outputs/edulearn`, located from the chat **Restyle Home screen layout**. HEAD was `30c8fb6`. The working directory already contained substantial Home, character, curriculum, map and release changes. Those changes were preserved; this audit did not reset, commit, deploy, modify hosted records, or install an APK.

Completed suites contain **253 passing tests**. All three Supabase-configured web release builds succeeded. Final `dart analyze` returned **No issues found**. Student Flutter line coverage is **61.70% (2,664/4,318 instrumented lines)**, limited to files present in that suite's LCOV report.

A separate Firebase emulator integration run recorded **4 passing and 2 failing scenarios** before it stalled. Its remaining **4 scenarios are not verified**. The current student web build exposes working login semantics and required-field validation, but rendered a blank screenshot with CanvasKit shader errors in the in-app browser. Neither result is waived by successful compilation.

The main fixed functional defect was collection of lesson evidence despite a teacher locking the chapter. Both backend paths now check that action. Malformed student Edge API request handling, local analyzer scope, omitted CI checks, stale map/navigation tests, and compatible vulnerable dependency versions were also corrected.

This is an evidence-bounded audit, not a claim that every application path has been manually reviewed or that the system is bug-free. Hosted services, real concurrent transactions, physical-device behavior, restore procedures, and the full compatibility matrix remain acceptance gaps.

## 2. Project inventory and architecture

| Area | Implementation and entry points | Audit coverage |
|---|---|---|
| Student app | Flutter/Dart, `apps/student_app/lib/main.dart`; SessionGate -> enrollment -> Home -> quarter paths -> VillageScreen; Gabay, profile, classroom and manuscripts | Source review of critical flows; 84 Flutter tests; 16 JavaScript tests; release build; limited browser check |
| Teacher portal | Flutter/Riverpod; `apps/teacher_web/lib/main.dart` chooses ConnectedTeacherPortal for Supabase, otherwise the Firebase portal | Entry point and backend contracts reviewed; 29 tests; release build |
| Admin portal | Flutter/Riverpod; `apps/admin_web/lib/main.dart`, AdminSession, role-specific repositories | Entry point and shared access logic reviewed; 10 tests; release build |
| Shared packages | `edulearn_core` models/calculations; `edulearn_ui` widgets/theme; `edulearn_backend` Supabase configuration, identity, RPCs, polling/Realtime | 36, 3 and 3 Flutter tests respectively |
| Current connected backend | Supabase Auth/Postgres/RLS; ten SQL migrations; student-api, lesson-api and staff-admin Edge Functions | Migration/RLS/identity/progress/classroom review; 28 embedded Postgres/engine/handler tests |
| Legacy student backend | JavaScript Cloud Functions; enrollment, grade quests, authoritative actions, classroom work, chapter gates, guardian summaries | 28 unit tests; typecheck; isolated integration attempt |
| Legacy teacher/admin backend | TypeScript Cloud Functions; staff/classes/codes, triggers and rollups | Compilation, 7 tests, isolated integration attempt |
| Security rules | Generated Firestore rules from two source files; Firebase Storage rules | Generation check; 9 Firestore rules tests; Storage source inspection |
| 3D runtime | Three.js and GLB assets, browser iframe or mobile loopback/WebView bridge; per-quarter navigation; model_viewer_plus companion | Routing, progression, camera-fit and asset tests; no new physical animation playthrough |
| Deployment | Firebase static Hosting for current pilot; Supabase backend; GitHub binary downloads; local staging/publishing scripts | Configuration/runbook inspection; web compilation only; no publishing |

Local tools: Flutter **3.41.6**, Dart **3.11.4**, Node **24.14.1**, Java **22.0.1**, Windows/PowerShell. Cloud Function manifests and CI specify **Node 22**. Deno was not available as a local executable. No AGENTS.md was found in the repository search or checked ancestor directories.

The inventory scan covered **447 source/config/test files and 76,047 lines** after excluding dependency trees, generated build/work folders and the generated Edge engine. This was an automated inventory/marker scan, not line-by-line human-equivalent review of all 447 files. See `work/system-audit/source-inventory.json`. The scan did not output secret values. Its narrow private-key/token patterns found no matching value in this scanned set; that is not a comprehensive secret-history audit.

### Data and trust boundaries

Supabase stores profiles, classes, roster identities, enrollments and student progress in public RLS-protected tables. Private schemas hold hashed enrollment codes, rate counters, answer keys, attempts, pinned catalogs, progress archives and action receipts. Classroom material, work, submissions, reading receipts, announcements, chapter gates and payload-free classroom change signals have separate tables. Foreign keys bind roster/enrollment identity; unique submission/action keys and revision checks protect duplicate writes. The embedded tests apply all migrations to real embedded Postgres with minimal Auth schema/role stubs.

The client carries a publishable/anon key. Server-only Edge clients use the service role, authenticate the bearer token and call privileged RPCs. The real game engine is bundled from the existing pure JavaScript implementation. It validates actions before committing progress through revision-checked RPCs. RLS and live profile records guard classroom membership; teacher and admin clients do not receive private answer keys.

The latest connected release guide identifies Supabase as the active classroom pilot. Older README sections, START_HERE instructions and `supabase/README.md` still describe earlier Firebase/default/migration states. Deferred pilot capabilities include attendance, messages, schedules, reward management, school rollups/exports, guardian delivery and profile/cover uploads. These are documented scope exclusions, not newly invented product requirements.

## 3. Defect register

| ID | Severity | Component | Observed defect / root cause | Fix or next action | Status |
|---|---|---|---|---|---|
| AUD-001 | Medium | Both game backends | `collectEvidence` was missing from the chapter-gated action lists. A valid clue in a locked current chapter returned HTTP 200 and committed progress. | Add the action to both gates; retain denial and unlocked-control tests. | Fixed locally; not deployed |
| AUD-002 | Medium | student-api | Null JSON/null data became HTTP 503; a progress-read request could supply an action receipt ID. Request containers and read-only data shape were not validated. | Return 400 for malformed JSON/containers and nonempty quest-read data before any database RPC. | Fixed locally; not deployed |
| AUD-003 | Medium | Analyzer | Root analysis included historical Dart copies under ignored `work/`, producing 135 diagnostics including missing relative imports. | Exclude `work/**`, retaining analysis of real application/package source. | Fixed; final analyzer clean |
| AUD-004 | Medium | CI/local verification | Supabase's current backend suite and `edulearn_backend` Flutter tests were absent from the standard verification path. | Add both suites to CI and tools/verify.ps1; add Supabase lockfile to npm cache inputs. | Fixed; added suites executed locally; remote CI not run |
| AUD-005 | Medium | Map test infrastructure | Six widget tests asserted an obsolete chapter-per-five-level layout; a navigation test combined the current curriculum with the retired Venue A terrain file. | Verify current quarter path stops, marker, paging and preserved progress; resolve navigation from the curriculum's environment declaration. | Fixed; all student Flutter and JS tests pass |
| AUD-006 | High advisory severity | Dependency trees | Vulnerable body-parser versions were present in both Firebase lockfiles; additional fast-uri/re2 advisories appeared in student tooling. | Compatible npm updates/audit fix, without force or a broad Firebase downgrade. | Partially remediated; residual advisories below |
| AUD-007 | High acceptance impact | Firebase integration | Quest-track/pinning/archive scenario exceeded a function's 60-second timeout. Retake scenario failed; later function discovery/load failed and the process stalled. Root cause is unresolved. | Reproduce with the specified Node 22 runtime, isolate the failing scenarios, investigate RPC/transaction/function lifecycle evidence, then run all ten scenarios. | Open; observed failures, not attributed to a proven code cause |
| AUD-008 | Low | Documentation | Current pilot documentation conflicts with earlier backend/deployment instructions. | Make the connected pilot the unambiguous default and clearly separate legacy setup. | Open; documented, no speculative runbook rewrite |
| AUD-009 | High acceptance impact in tested browser | Student web rendering | Current release produced a blank screenshot while AX semantics remained available; CanvasKit logged shader compilation errors. | Reproduce in supported external browsers/GPU environments and establish a supported rendering configuration. | Open; environment-specific observation, not proven universal failure |

No new Critical defect was confirmed. Severity of a dependency advisory does not establish exploitability in the live Supabase pilot. No production exploit testing was performed.

## 4. Test execution summary

Each row below counts runner test cases once. Functional/security/data-integrity coverage inside a suite is not added a second time as separate tests. Builds, static checks and manual acceptance checks are listed separately.

| Test category / suite | Planned | Passed | Failed | Blocked | Not run / unverified |
|---|---:|---:|---:|---:|---:|
| Shared backend Flutter | 3 | 3 | 0 | 0 | 0 |
| Shared core Flutter | 36 | 36 | 0 | 0 | 0 |
| Shared UI Flutter | 3 | 3 | 0 | 0 | 0 |
| Admin Flutter | 10 | 10 | 0 | 0 | 0 |
| Teacher Flutter | 29 | 29 | 0 | 0 | 0 |
| Student Flutter | 84 | 84 | 0 | 0 | 0 |
| Student JavaScript logic/navigation/camera | 16 | 16 | 0 | 0 | 0 |
| Supabase engine/Postgres/Edge-handler | 28 | 28 | 0 | 0 | 0 |
| Teacher/admin Firebase unit | 7 | 7 | 0 | 0 | 0 |
| Student Firebase unit | 28 | 28 | 0 | 0 | 0 |
| Firestore rules | 9 | 9 | 0 | 0 | 0 |
| Completed suite subtotal | **253** | **253** | **0** | **0** | **0** |
| Firebase emulator integration | 10 | 4 | 2 | 0 | 4 |

The last integration four are classified unverified because the run was explicitly interrupted after it stalled; no success is inferred from an earlier audit or chat. The process exit was nonzero (`4294967295`, represented as -1), including the interruption. A shutdown rules-runtime NullPointerException occurred after stopping; it is not evidence of an application vulnerability.

| Static/build check | Actual result | Evidence under work/ |
|---|---|---|
| Generated Firestore rules | Pass | verify-rules-generated.log |
| Final Dart analyzer | Pass, no issues | system-audit/analyze-final.log |
| Teacher TypeScript build | Pass, included in npm test | system-audit/firebase-retest.log |
| Student backend TypeScript check | Pass | system-audit/student-typecheck-final.log |
| Student/teacher/admin Supabase web releases | All three exit 0 | system-audit/build-results.json and build-*.log |
| Supabase npm dependency scan | Exit 0; no reported advisories | audit-supabase-dependencies.json |
| Teacher Firebase npm dependency scan | Exit 1; 2 moderate entries remain | system-audit/firebase-dependencies-final.json |
| Student Firebase npm dependency scan | Exit 1; 5 high, 5 moderate entries remain | system-audit/student-dependencies-final.json |

Web builds warned about a referenced Cupertino font family and included Wasm dry-run guidance. Compilation success does not establish that every icon renders or that Wasm works. Wasm and native iOS compatibility were not accepted in this audit.

### Baseline before fixes

The initial standard verifier exited 1: root analyzer failed (135 diagnostics in historical work files), student Flutter ended at 78 passing / 6 failing, and student JavaScript ended at 15 passing / 1 failing. Shared core/UI, admin/teacher Flutter, both Firebase unit backends, student typecheck and rules checks passed. Separate initial Supabase execution passed 21 tests. Baseline dependency scans reported 3 entries (1 high / 2 moderate) for teacher Firebase and 13 (6 high / 7 moderate) for student Firebase. See `work/system-audit/baseline/verify.json` and its referenced baseline logs, plus the initial dependency JSON files. Archived logs from older dates that were not steps in this baseline JSON are not new audit evidence.

## 5. Detailed results and reproductions

Machine-readable suite counts are in `work/system-audit/test-summary.json`; runner logs are the source of truth. `test-cases.json` is a compact index of named results recoverable from the logs, plus explicit manual acceptance cases. Concurrent Flutter output does not name every individual success, so the index is not a substitute for runner totals or a complete requirements-to-test catalog. Full input/assertion detail remains in each test source.

### AUD-001 regression

- Preconditions: generated real Grade 6 engine/catalog; synthetic valid student context; first chapter locked; Supabase transport stubbed, real handler and engine used.
- Data: actual first lesson clue ID, matching track ID, new synthetic action ID.
- Steps: invoke actual TypeScript student-api handler with `studentAction/collectEvidence`; inspect status/body and commit calls.
- Expected: 403 `chapter_locked`, no commit.
- Before fix: 200; failing assertion recorded in `work/audit-edge-before.log`.
- After fix: 403 and no commit. An unlocked control still returns 200 with the clue in the real engine state. Legacy gate test covers rejection/unlocked allowance for Grades 4, 5 and 6.
- Evidence: `supabase/tests/student-api.test.mjs`, `apps/student_app/firebase/functions/test/chapter-gates.test.js`, `work/audit-edge-after.log`, final backend logs.

### AUD-002 regression

- Preconditions: same handler harness, no real account or external network calls.
- Data: JSON null, array body, null/array data, and quest-read data with an action ID.
- Steps: send each shape and inspect response plus all RPC calls.
- Expected: 400 and zero RPC calls.
- Before fix: null containers returned 503; quest-read receipt input returned 200. Array rejection already passed and is retained as a control.
- After fix: all five shapes return 400 before RPC; seven Edge-handler tests pass including AUD-001 controls.
- Transport authentication is stubbed in this harness. This does not certify hosted Auth or Deno execution.

### AUD-005 map/navigation regression

The six prior widget failures were missing old labels such as `Q1 / C1`; the current Grade 6 route renders quarter path pages. Updated tests exercise the real JourneyMapScreen, current path stop IDs and level ranges, the saved character marker, explicit initial quarter entry, forward/backward paging and browsing all four quarters without changing saved journey JSON. Old machine-specific font loading and screenshot side effects were removed from these tests. The separate current chapter-map suite still verifies locks, real progression, 120-level sequencing and reward replay behavior.

The JavaScript failure was `Destination is not on walkable ground`: its old hardcoded terrain file did not match the new curriculum coordinates. Reading `venue.environment.navigation` restored a meaningful current-terrain test. It still checks every lesson route, frontier constraints, movement on ground, transition speed/no teleport, one arrival callback and out-of-world rejection.

Targeted map rerun: 9 tests passed. Complete student rerun: 84 passed. Complete JavaScript suite: 16 passed. Intermediate failed test edits/command invocation mistakes were investigated and corrected; they are not represented as application passes. In particular, an early targeted command ran from the repository root instead of the app directory, and a helper initially had a Windows text-encoding mismatch. Final commands use the correct app directory and UTF-8 source.

### Emulator integration

Passed: revoked-admin denial despite a valid token; admin roster/passcode provisioning and official-name enrollment; authoritative rewards/tenant isolation/teacher lessons/recovery; classroom publication/targeting/private grading/updates.

Failed: server grade selection/pinned catalogs/archives; retakes/best-score/reopening. Quest-track function timeout and later function-load failure are preserved in `work/system-audit/integration.log`. Node 24 was used by the emulator instead of the manifest's Node 22. Builds and coverage ran concurrently on the same machine, so resource contention is a possible contributor, not an established explanation. No timeout was raised merely to obtain a green result. No unproven backend rewrite was applied.

### Browser smoke

The fresh student release was served from `work/system-audit/builds/student_app`. The first browser call timed out; after the build workload ended its existing tab was inspected. Accessibility showed the three labeled fields and enrollment actions. Submitting empty fields produced all three expected required-field messages. No credentials were entered and no student was enrolled.

Visual output was blank. `work/system-audit/login-validation.png` and `browser-console.json` preserve the screenshot and CanvasKit shader errors. `browser-validation-ax.txt` preserves successful validation semantics. Thus semantic form validation passed, visual smoke failed, and full browser accessibility/usability remains unverified. The earlier local preview on port 8766 was recognized as stale and was not counted as current acceptance.

## 6. Code changes made by this audit

| Files | Reason / defect |
|---|---|
| supabase/functions/student-api/index.ts | AUD-001 and AUD-002: guard evidence collection; validate request shapes and malformed JSON |
| supabase/tests/student-api.test.mjs | Regression harness executing actual handler/engine with synthetic transport |
| apps/student_app/firebase/functions/src/chapter-gates.js | AUD-001: equivalent legacy gate |
| apps/student_app/firebase/functions/test/chapter-gates.test.js | Grade 4/5/6 locked and unlocked controls |
| analysis_options.yaml | AUD-003: exclude historical work snapshots |
| .github/workflows/ci.yml; tools/verify.ps1 | AUD-004: current backend and shared-backend tests |
| apps/student_app/test/q1_map_preview_test.dart; q3_map_test.dart; q4_map_test.dart; quest_screens_test.dart; quarter_map_checks.dart | AUD-005: current path map behavior, saved progress and portable test setup |
| apps/student_app/test/journey_navigation_test.mjs | AUD-005: curriculum-selected terrain and retained transition assertions |
| firebase/functions/package-lock.json; apps/student_app/firebase/functions/package-lock.json | AUD-006: compatible dependency updates |
| docs/audits/2026-10-25-system-audit.md | This report |

No Home styling/layout, character assets, curriculum data, movement controls, state model, database schema, production data or public routes were changed by this audit. Existing changes in those files belong to the prior work and remain in the working directory. Audit evidence/builds are under ignored `work/system-audit`; student LCOV is under `apps/student_app/coverage`.

The last aggregate `work/verify.json` includes an intermediate student failure while test edits were in progress. The final student coverage run, final analyzer and final backend reruns listed above supersede those individual intermediate results. Do not present that intermediate JSON as an entirely green final verify run.

## 7. Security findings

The locked-chapter gap was reproduced without contacting production. It allowed clue state to change but does not establish that locked chapters could be completed or arbitrary scores forged. Both implementations now reject the action.

Existing SQL tests verify RLS, private-schema denial, live role revocation, protected direct progress writes, invitation hashing, single-use/recovery behavior, duplicate numbers, scoped classes/rosters, revision conflicts and idempotent action receipts. Classroom tests verify hidden answer keys/scores, owner access, retakes, deadlines, shuffling and edited-attempt invalidation. These are bounded positive/negative checks, not complete security certification.

Dependency advisories were retrieved on the audit date. The [body-parser maintainer advisory](https://github.com/expressjs/body-parser/security/advisories/GHSA-27r3-jxmh-p828) identifies denial of service through compressed bodies and patches 2.4.0/1.20.9. Lockfiles now resolve patched versions, and backend unit/build checks passed afterward. Actual malicious compressed production requests were not sent.

Remaining teacher Firebase audit entries: `uuid` and dependent `gaxios`, both moderate in npm's report. Remaining student Firebase entries: five high dependency-path entries associated with a pinned `@grpc/grpc-js` in Firebase client/rules tooling, and five moderate entries involving telemetry/CLI/uuid paths. These package entries are not ten independent exploits. The [gRPC maintainer advisory](https://github.com/grpc/grpc-node/security/advisories/GHSA-m9gg-hp2v-232j) is conditional on server certificate/auth-context configuration. Such a vulnerable server configuration was not established in this application. The affected Firebase client is a development dependency here; inspect actual reachable production usage before assigning live risk.

`npm audit fix --force` proposed major version changes/downgrades to Firebase tooling. It was not applied. The residual dependency issue remains open for a deliberate parent-dependency upgrade or justified compatible override with rules/integration retesting. Supabase npm's zero findings do not cover Dart packages, remote Deno imports, browser vendor files, SQL design, or all application code. No comprehensive Dart/Deno vulnerability scan was available.

The existing lesson upload path checks declared size/type, UTF-8 validity and basic PDF header/trailer structure. This is not malware scanning or full PDF validation. Unbounded classroom/workspace aggregation and growing action receipt history remain performance review recommendations; no load threshold or production outage was demonstrated. Wildcard CORS alone was not labeled a vulnerability because these APIs require explicit bearer authentication.

## 8. Coverage, exclusions and outstanding plan

Student LCOV: **2,664 hit / 4,318 instrumented lines = 61.70%**. See `work/system-audit/coverage-summary.json`. Statement/branch/function coverage and an overall whole-project percentage were not established. Files not instrumented by this suite must not be treated as covered. Native WebView/audio/model rendering and hosted Edge handlers are particularly important gaps even when surrounding widget tests pass.

| Test ID | Remaining acceptance objective | Status | Needed evidence |
|---|---|---|---|
| MAN-01 | Hosted Supabase Auth/Storage/Realtime/Edge end to end | Blocked | Disposable staging project and synthetic actors; do not run the privileged connected probe against real school data |
| MAN-02 | Android greeting/audio, real walk cycles, input and all four settings | Blocked | Physical-device run and observable feet/audio; asset clip existence alone is insufficient |
| MAN-03 | Full current browser visual/accessibility workflows | Failed/incomplete | Resolve CanvasKit blank rendering in the tested environment, then keyboard/labels/error/recovery and signed-in journeys |
| MAN-04 | Supported browser/device/OS matrix | Not run | Agreed supported matrix and actual execution |
| MAN-05 | Backup restore and rollback rehearsal | Blocked | Disposable database backup, restore target and integrity comparison |
| MAN-06 | Load, real conflicting transactions and recovery | Not run | Representative workload, SLOs, isolated data; replay/revision unit tests do not prove concurrent database scheduling |
| MAN-07 | Current Android release/signature/install | Not run | New APK build, signature verification and upgrade/device test; prior-chat artifacts do not count |
| MAN-08 | Deno Edge typecheck/runtime | Blocked | Available Deno runtime or isolated Edge staging execution |
| INT-RETEST | All ten Firebase integration scenarios | Failed/incomplete | Isolate failures on specified Node 22, correct established causes and rerun the complete suite |

Fresh-install/recovery/deployment checks were reviewed against documentation but not rehearsed from a clean machine. Migration forward application is tested in embedded Postgres; no migration rollback or school-data restore was attempted. Email/push delivery is outside the stated pilot and was not tested. Device-dependent speech and physical GLB walking remain explicit acceptance tasks.

## 9. Remaining issues and priorities

1. Resolve AUD-007 and run all integration scenarios on the supported runtime. Preserve the current failing logs; distinguish emulator lifecycle/resource issues from application defects using a minimal reproduction.
2. Resolve or formally accept the reachable residual dependencies, keeping development-tool and deployed-service exposure separate. Add recurring dependency checks after remediation.
3. Resolve the observed browser rendering failure and complete actual signed-in teacher/admin/student workflows in disposable staging. Include rejected cross-class requests and revoked sessions.
4. Verify Android startup, upgrade, saved-state recovery, speech and real movement animation in all quarters; then rehearse database backup restore/rollback.
5. Reconcile backend/setup documentation and complete the supported-browser/runtime matrix and performance acceptance criteria.

## 10. Deployment readiness

| Acceptance gate | Result |
|---|---|
| Current web releases compile | Met: three builds exit 0 |
| Analyzer and completed unit/widget/SQL/rules regressions | Met for the recorded scope |
| Every critical workflow works end to end | Not met: integration failures and missing hosted/device evidence |
| Authentication/authorization verified | Partially met by isolated negative tests; hosted boundaries not accepted |
| Critical/high blocking findings resolved or accepted | Not met: residual dependency and acceptance failures remain |
| Error handling, failure recovery and concurrent operations | Partially tested; comprehensive recovery/load not accepted |
| Deployment/rollback/backup | Reviewed only; no rehearsal |
| Supported browser/device visuals and input | Not met |

**NOT READY.** Keep the fixes for review and further isolated testing. No risk was silently accepted and no production deployment was performed. The blocked/unverified rows above are the concrete remaining work needed before system acceptance can be reconsidered.
