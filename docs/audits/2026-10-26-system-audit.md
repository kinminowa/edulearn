# EduLearn system audit — 26 October 2026

Latest consolidated report: [final system audit](2026-10-26-final-system-audit.md).

Later follow-up: [character locomotion and browser acceptance](2026-10-26-browser-release-readiness.md) documents the locomotion correction and visual greeting/progression/restart evidence; browser speech was removed at the user’s request. This report preserves the earlier audit snapshot and counts.

## 1. Executive summary

**NOT READY for production acceptance. Ready for continued disposable-staging testing.** The current automated suites pass, but the expanded character roster contains a reproduced locomotion failure, and the final Android candidate has not been tested on a physical device. No remaining release risk has been treated as implicitly accepted.

This report supersedes the readiness assessment in the [25 October audit](2026-10-25-system-audit.md), retaining its historical failures. See also the [acceptance follow-up](2026-10-25-acceptance-followup.md) and [character selection investigation](2026-10-26-character-selection.md).

The fresh baseline passed all 15 verification steps before this audit's additional fixes. Final automated suites contain **315 passing named cases, zero failures or skips**. The recent Node 22 Firebase integration run passed **10/10** separately; these ten are retained evidence, not claimed as newly rerun after unrelated Edge/tooling changes. The live staging connected probe passed after the Edge changes. The student web and QA Android v16 release builds succeeded.

New fixes reject malformed lesson/staff requests before writes, require actual booleans for privileged staff changes, derive release checks from the manifest, reset character movement cadence at spawn, and restrict Windows emulator cleanup to the owned runtime. Existing user Home, terrain, art and curriculum work was preserved. No production deployment or production data mutation was performed.

## 2. Project inventory

Workspace: the EduLearn repository located through the Restyle Home screen work. The working tree contains substantial pre-existing uncommitted changes; this report describes the tested working tree, not an immutable published commit.

| Module | Architecture and reviewed boundaries | Verification |
|---|---|---|
| Student | Flutter/Dart; enrollment, StudentStore, Home, profile/classroom/Gabay, quarter maps, WebView/iframe bridge, Three.js/GLB gameplay | 107 Flutter, 18 JS; real Chrome journeys; web/APK builds |
| Teacher | Flutter/Riverpod, connected Supabase portal and legacy Firebase path | 29 Flutter; role and classroom staging checks |
| Admin | Flutter/Riverpod, authenticated role management and shared repositories | 10 Flutter; protected handler and staging permissions |
| Shared | edulearn_backend identity/RPC/Realtime, core models, UI | 4/36/3 Flutter cases |
| Supabase | Auth, Postgres/RLS, Storage, Realtime; 12 migrations; student-api, lesson-api, staff-admin | 56 local cases; Deno checks; isolated hosted probes |
| Firebase | Legacy student JavaScript and teacher TypeScript functions, Firestore/Storage rules | 29/7 unit cases, typecheck, 11 rules cases, retained 10 integration scenarios |
| Mobile/native | Kotlin/Android manifest, release signing, speech/WebView/asset server configuration | Source review and signed QA16 build; earlier device evidence retained |
| Delivery | CI, Node 22 verification, release staging/publishing scripts, Firebase static pilot Hosting and GitHub APK downloads | Read-only current release verification, manifest tests; no publishing |

Runtime evidence: Node **22.23.4**, Flutter **3.41.6**, Dart **3.11.4**, Chrome **155.0.8059.85**, local Deno **2.9.6**. The hosted staging probe identified Edge **1.77.8**, compatible Deno **2.1.4**; local Deno is not represented as the hosted version.

The inventory snapshot covers **665 source/config/document files and 205,630 lines**, including large curriculum/generated content. It records hashes and module counts in `work/system-audit-2026-10-26/inventory.json`. Inventory scanning does not mean every line received semantic review. Critical entry points, role/identity/session boundaries, RLS/RPCs, transactions, progress, character routing, native bridge, deployment and test scripts were inspected. Literal RPC calls all resolve to migration definitions. Dynamic calls were reviewed separately.

Grade 4/5 content and other documented pilot limitations remain scope limitations, not invented completed features. External integrations include Supabase, Firebase/Google Cloud, GitHub binary hosting, native Android speech and browser WebGL/CanvasKit.

## 3. Defect register

“Fixed” below distinguishes local/staging evidence from an unperformed production rollout.

| ID | Severity/component | Defect and root cause | Fix | Status |
|---|---|---|---|---|
| AUD-001 | Medium/game authorization | Evidence collection omitted from chapter-gated actions | Gate both backend paths with denial and unlocked controls | Fixed; current staging tested; production rollout pending |
| AUD-002 | Medium/student API | Invalid JSON containers/read payloads reached error/RPC paths | Parse/container/read-shape validation | Fixed; regression suite passes |
| AUD-003 | Medium/analysis | Historical work copies polluted analyzer inputs | Exclude work snapshots | Fixed; no analyzer issues |
| AUD-004 | Medium/verification | Current Supabase/shared backend suites omitted from verification | Add local/CI checks | Fixed locally; remote CI not executed here |
| AUD-005 | Medium/maps/tests | Obsolete layout and retired terrain assumptions | Current quarter/curriculum assertions | Fixed; current suites pass |
| AUD-006 | High advisory severity/dependencies | Vulnerable transitive Firebase tooling and reachable legacy multipart paths | Compatible parent updates and scoped overrides | Fixed in three npm trees; fresh audits zero |
| AUD-007 | High/integration acceptance | Stale artwork expectation plus unsupported-runtime/resource/lifecycle interference obscured results | Current-catalog assertions, Node22, serial isolated runs and bounded timeouts | 10/10 pass; no speculative transaction rewrite |
| AUD-008 | Low/docs | Historical setup conflicted with active connected pilot | Mark historical guides; require Node22; identify active backend | Fixed |
| AUD-009 | High/browser acceptance | Embedded browser blank screenshot and shader errors | Reproduce external Chrome/default CanvasKit and inspect GPU/rendering | External Chrome passes; broader matrix unverified |
| AUD-010 | Medium/lesson and staff APIs | Malformed JSON/null produced 503 instead of client error | Explicit parse/object guards return 400 | Fixed locally and deployed only to staging |
| AUD-011 | Medium/staff API | Missing/nonboolean flags coerced to false, enabling unintended privileged changes by an authorized admin | Require boolean disabled/admin before writes | Fixed; local controls and hosted negatives pass |
| AUD-012 | Low/release tooling | Checker hardcoded build2 while published manifest specifies build4 | Validate and derive version/tag from manifest | Fixed; live read-only check passes |
| AUD-013 | High/character acceptance | 14 expanded models have only Head/Body and Greeting, no limb rig or Walk; moving fallback cannot animate limbs | Requires appropriate rigged/animated assets and acceptance testing | **Open; reproduced in Chrome** |
| AUD-014 | Medium/animation | Movement origin remained zero after spawn/teleport, creating an extreme first-frame cadence | Reset animation position in setPosition | Fixed; before/after regression and Chrome pass |
| AUD-015 | Low/test tooling | Cleanup killed any port8080 owner after CLI exit | Inspect Java executable, emulator jar and exact project ownership | Fixed; ownership controls and real rules run pass |
| CHAR-001 | High/selection | Home preference and canonical StudentStore character diverged; lookup covered only four IDs | Canonical persisted selection, legacy migration and full 18-ID routing | Fixed; all18 mapping/loader tests; final physical check deferred |

Severity reflects demonstrated impact in the tested scope. AUD-011 requires an authorized administrator; it is not an unauthenticated privilege escalation. AUD-009's external result does not prove every embedded/browser GPU combination works.

## 4. Test execution summary

Counts refer to named runner cases, not assertions, suite commands, or repeated targeted runs.

| Category | Planned | Passed | Failed | Blocked | Not run |
|---|---:|---:|---:|---:|---:|
| Flutter: backend/core/UI/admin/teacher/student | 189 | 189 | 0 | 0 | 0 |
| Student JavaScript | 18 | 18 | 0 | 0 | 0 |
| Supabase local backend/handler | 56 | 56 | 0 | 0 | 0 |
| Teacher/student Firebase unit | 36 | 36 | 0 | 0 | 0 |
| Firestore rules and cleanup ownership | 11 | 11 | 0 | 0 | 0 |
| Dependency compatibility, real Pub/Sub included | 3 | 3 | 0 | 0 | 0 |
| Release manifest validation | 2 | 2 | 0 | 0 | 0 |
| **Fresh automated total** | **315** | **315** | **0** | **0** | **0** |
| Retained recent Node22 integration | 10 | 10 | 0 | 0 | 0 |
| Separate acceptance workflow ledger | 23 | 16 | 1 | 1 | 5 |

Additional non-case checks: analyzer clean, student Firebase typecheck, all three Edge Deno checks, three zero-advisory npm audits, web and Android release builds. The baseline compatibility suite explicitly skipped Pub/Sub without its emulator; the final real-emulator rerun passed all three, replacing that skip in the final totals.

The acceptance ledger includes retained recovery/character-loader evidence, explicit final-device deferral and future acceptance gaps. Its failed case is the actual expanded-model locomotion check. It is intentionally separate from the green automated suite total.

Hosted workflows, browser journeys, recovery rehearsals and gaps are tracked separately in `work/system-audit-2026-10-26/acceptance-cases.json`; do not add targeted reruns to the 315. Remote CI and production rollout were not run. Payments and webhooks are not implemented product integrations, so their acceptance tests are not applicable.

## 5. Detailed test results

Every automated case has an ID, named objective, preconditions, fixture/source reference, execution steps, expected/actual result, status, evidence and associated defect in `automated-cases.json`. Machine Flutter logs preserve complete names; `suite-summary.json` provides reconciled totals. Workflow-specific steps/data are in `acceptance-cases.json`. Evidence files are under `work/system-audit-2026-10-26` unless stated otherwise.

| Regression/workflow | Before | After/evidence |
|---|---|---|
| AUD-010/011 actual Edge handlers | 14 failures among 26 boundary/control cases | 26/26; full Supabase56/56; edge-boundaries-before.log, supabase-after.log |
| Hosted staff/lesson negatives | Reproduced locally before fix; no deliberate harmful staging mutation needed | 14 requests return400; teacher state/roles unchanged; staging-edge-results.log |
| Protected staging connected probe | Existing synthetic actors and disposable project only | Auth/enrollment/classes/storage/submission/grading/Realtime/revocation and18 characters pass; connected-staging.log |
| Release checker | Expected hardcoded2, actual manifest4 | Derived current tag; actual HTML/APK redirect/size metadata pass; release-check-node22-before.log, release-check-after.log |
| Spawn cadence | New regression fails before fix; prior runtime first-frame rate about4738 | Unit regression passes; actual Chrome firstFrameRate1.7718; motion-before.log, student-js-after.log, walk-acceptance.json |
| Locomotion asset gap | Binary audit:14 lack Walk/limb bones | Chrome Rizal5 changed bones vs Emilio0 over60 moving frames; walk-acceptance.json records one expected open Fail |
| Cleanup | Unsafe unrestricted taskkill path confirmed in source | Positive/negative ownership controls and actual11-case rules run; rules-after.log |
| Browser login | Initial Playwright fill did not commit Flutter field values; kept harness failure evidence | Real keyboard input, validation, synthetic enrollment, Home, Profile, Classroom and gameplay passed; browser-journey logs/screenshots |
| Character mapping | Home Andres could coexist with canonical Rizal | All18 persisted/restored/loaded correct models; Andres gameplay request verified; prior all18 loader evidence retained |

Firebase failures were investigated separately: stale quarter-artwork expectations were fixed without weakening pinned catalog/archive checks; isolated retake/best-score/reopen passed. All ten then passed serially under Node22 without competing builds. Retained logs are in `work/acceptance-2026-10-25`, including character-fix-integration-node22.log. A concurrent-build startup/deadline failure and post-test Java shutdown exception remain recorded as lifecycle evidence.

Recovery evidence retained from the same acceptance work: a full logical PostgreSQL17.11 restore matched58 tables/392 rows/one sequence and414 effective client ACL checks; Storage synthetic bytes were deleted/restored and compared; real conflicting actions survived, duplicate replay was idempotent and altered-ID replay returned409. These prove the exercised data/permission recovery paths, not a managed-provider outage or load SLO.

## 6. Code changes

This table identifies audit changes; it does not attribute the entire dirty tree to this audit.

| Files | Purpose |
|---|---|
| supabase/functions/lesson-api/index.ts; staff-admin/index.ts; supabase/tests/edge-boundaries.test.mjs | AUD-010/011 request guards and real handler regression/valid controls |
| tools/release-version.mjs; release-version.test.mjs; check-connected-release.mjs | AUD-012 manifest-derived safe version/tag validation |
| apps/student_app/assets/village/territory_world.mjs; test/character_motion_test.mjs | AUD-014 reset spawn/teleport movement basis |
| apps/student_app/firebase/functions/rules/run.cjs; owned-runtime.cjs; ownership.test.js | AUD-015 verified cleanup ownership |
| tools/verify.ps1; .github/workflows/ci.yml | Include release validation; retain Node22 and complete backend checks |
| README.md; START_HERE.md; supabase/README.md; docs/connected-pilot-release.md | AUD-008 current pilot/runtime and historical guidance |
| Character mapping files listed in the linked character report | CHAR-001 canonical selection,18-ID models/markers and safe mobile asset routing |

Previous chapter/session/Realtime/dependency fixes and their exact files are documented in the linked earlier reports. Only the two newly changed Edge handlers were deployed to disposable staging for this audit. No production deployment occurred.

## 7. Security findings

Fresh npm audits report **zero advisories** in teacher Firebase, student Firebase and Supabase trees, including development dependencies. Production-reachable legacy gaxios multipart UUID uses a compatible CommonJS override; Firebase CLI/gRPC/PubSub findings are development tooling paths. Real multipart HTTP and Pub/Sub publish/receive/ack checks pass. No force upgrade or unexplained high-risk acceptance was used.

Authorized staff malformed flags were the new medium-risk finding. Boolean validation now precedes writes. Malformed containers return400; missing authentication401; nonadmin staff access403; valid true/false controls still work. Staging verifies teacher/student/admin separation, cross-class denial and revoked sessions. Client permission checks are backed by server/RLS checks.

The inventory found no private-key marker in scanned tracked source; ignored credentials and Git history are excluded. This is not a comprehensive secret scan. Dart/Deno/vendor GLB/JS dependency ecosystems do not inherit npm's zero-advisory result. No production penetration/load test was performed. The API uses explicit bearer authorization rather than ambient session cookies; this does not imply universal CSRF immunity.

Source review also identified capacity questions around growing workspace JSON aggregates/receipts and a legacy deployment preflight that lacks explicit integration-presence/freshness provenance. These are review recommendations, not demonstrated outages or executed deployment exploits.

## 8. Test coverage and gaps

Fresh student Flutter LCOV: **62.49% (2,715/4,345 instrumented lines)**. Snapshot: student-lcov.info and coverage.json. This is line coverage for files emitted by that suite, not repository, branch, native Kotlin, Three.js, SQL or end-to-end coverage.

Mapping tests exercise all18 characters and migration/error controls. The actual loader verified all18 GLBs, normalized bounds and model identity. Chrome visually exercises Andres; that is distinct from all18 complete manual gameplay journeys.

Missing evidence includes final-APK physical interaction/settings/speech/walking/progression/restart acceptance, Firefox/Safari/iOS and other supported GPUs, sustained representative load with agreed SLOs, complete screen-reader/manual accessibility evaluation, managed infrastructure restoration and current remote CI. Earlier physical greeting, restart, progression, signature/upgrade/recovery evidence remains useful but does not substitute for the final changed build.

## 9. Remaining issues

1. **AUD-013:**14 selectable character assets lack usable locomotion; authored rigs/clips and visual retests are required.
2. **MAN-02/MAN-07:**QA16 is built and signed but final physical acceptance is deferred at the user's request. Earlier device runs do not establish final behavior.
3. **MAN-04:**The supported browser/device/OS matrix needs agreement and execution beyond tested Windows Chrome/mobile viewport and earlier TECNO Android14.
4. **MAN-06:**Real conflict/replay recovery passed; sustained load/capacity acceptance remains not run without representative workload/SLOs.
5. **MAN-05:**Logical database/ACL and Storage recovery passed; managed infrastructure outage and production rollback are untested.
6. Remote CI and production migration/Edge/mobile/static rollout remain unperformed. No undocumented risk waiver has been inferred.

MAN-01 staging service/permission checks and MAN-08 local typecheck/actual hosted runtime checks passed within the documented scope. The earlier in-app browser failure was not reproduced in external Chrome; compatibility beyond that evidence remains open.

## 10. Deployment readiness

**NOT READY.** Successful315-case automation,10-case integration evidence, hosted service checks, recoveries and signed builds support continued staging testing. They do not close the reproduced character locomotion defect or required final physical and compatibility acceptance.

QA artifact: `work/system-audit-2026-10-26/android-qa-v16.apk`; package `ph.edulearn.edulearn.qa`, versionCode16/versionName0.1.0. SHA-256 `5f2e798bd44750ad2d0924185137939894ffdd73595c17e7f984150211f87c73`. Release certificate SHA-256 `4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8`. No install or original-app data clearing occurred in this audit.

Before production acceptance: close AUD-013; execute final supported-device journeys; complete the agreed compatibility and capacity/recovery requirements; run remote CI on an immutable candidate; review and explicitly authorize rollout/rollback. No claim of a completely bug-free system is made.
